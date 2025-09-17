class AddModerationFieldsToReviews < ActiveRecord::Migration[7.2]
  def change
    add_column :reviews, :flagged_for_moderation, :boolean
    add_column :reviews, :flag_reason, :text
    add_column :reviews, :moderated_by, :integer
    add_column :reviews, :moderated_at, :datetime
  end
end
