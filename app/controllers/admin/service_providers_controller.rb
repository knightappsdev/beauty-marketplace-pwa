class Admin::ServiceProvidersController < Admin::BaseController
  before_action :set_service_provider, only: [:show, :edit, :update, :destroy]

  def index
    @service_providers = ServiceProvider.page(params[:page]).per(10)
  end

  def show
  end

  def new
    @service_provider = ServiceProvider.new
  end

  def create
    @service_provider = ServiceProvider.new(service_provider_params)

    if @service_provider.save
      redirect_to admin_service_provider_path(@service_provider), notice: 'Service provider was successfully created.'
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @service_provider.update(service_provider_params)
      redirect_to admin_service_provider_path(@service_provider), notice: 'Service provider was successfully updated.'
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @service_provider.destroy
    redirect_to admin_service_providers_path, notice: 'Service provider was successfully deleted.'
  end

  private

  def set_service_provider
    @service_provider = ServiceProvider.find(params[:id])
  end

  def service_provider_params
    params.require(:service_provider).permit(:user_id, :business_name, :description, :phone, :address, :city, :state, :postal_code, :country, :latitude, :longitude, :active, :subscription_type, :subscription_expires_at, :minimum_charge, :rating, :total_reviews, :profile_image, :business_hours, :specialties)
  end
end
