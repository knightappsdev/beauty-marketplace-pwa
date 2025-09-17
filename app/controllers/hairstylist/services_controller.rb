class Hairstylist::ServicesController < ApplicationController
  before_action :authenticate_user!
  before_action :ensure_hairstylist!
  before_action :set_service_provider
  before_action :set_service, only: [:show, :edit, :update, :destroy]

  def index
    @services = @service_provider.services.includes(:service_provider).order(:category, :name)
    
    # Filter by category if provided
    if params[:category].present?
      @services = @services.where(category: params[:category])
    end
    
    # Filter by active status
    if params[:status] == 'inactive'
      @services = @services.where(active: false)
    elsif params[:status] != 'all'
      @services = @services.where(active: true)
    end
    
    @services = @services.page(params[:page]).per(10)
    
    # Get service statistics
    @service_stats = {
      total: @service_provider.services.count,
      active: @service_provider.services.active.count,
      inactive: @service_provider.services.inactive.count,
      categories: @service_provider.services.select(:category).distinct.count
    }
  end

  def show
  end

  def new
    @service = @service_provider.services.build
    set_form_data
  end

  def create
    @service = @service_provider.services.build(service_params)
    
    if @service.save
      redirect_to hairstylist_services_path, notice: 'Service was successfully created.'
    else
      set_form_data
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    set_form_data
  end

  def update
    if @service.update(service_params)
      redirect_to hairstylist_services_path, notice: 'Service was successfully updated.'
    else
      set_form_data
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @service.update(active: false)
    redirect_to hairstylist_services_path, notice: 'Service was deactivated successfully.'
  end

  private

  def ensure_hairstylist!
    unless current_user&.hairstylist?
      redirect_to root_path, alert: 'Access denied. Hairstylist account required.'
    end
  end

  def set_service_provider
    @service_provider = current_user.service_provider
    
    unless @service_provider
      redirect_to root_path, alert: 'Service provider profile not found. Please contact support.'
    end
  end

  def set_service
    @service = @service_provider.services.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    redirect_to hairstylist_services_path, alert: 'Service not found.'
  end

  def service_params
    params.require(:service).permit(
      :name, :description, :price, :duration, :category, :active,
      :special_equipment, :preparation_notes, :aftercare_instructions
    )
  end

  def set_form_data
    @categories = [
      ['Hair Cut', 'hair_cut'],
      ['Hair Color', 'hair_color'],
      ['Hair Styling', 'hair_styling'],
      ['Hair Treatment', 'hair_treatment'],
      ['Manicure', 'manicure'],
      ['Pedicure', 'pedicure'],
      ['Facial', 'facial'],
      ['Makeup', 'makeup'],
      ['Eyebrow', 'eyebrow'],
      ['Eyelashes', 'eyelashes'],
      ['Massage', 'massage'],
      ['Other', 'other']
    ]
  end
end