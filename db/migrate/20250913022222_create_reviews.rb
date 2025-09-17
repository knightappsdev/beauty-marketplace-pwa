class CreateReviews < ActiveRecord::Migration[7.2]
  def change
    create_table :reviews do |t|
      t.references :user, null: false, foreign_key: true
      t.references :service_provider, null: false, foreign_key: true
      t.references :booking, null: false, foreign_key: true
      t.integer :rating
      t.string :title
      t.text :comment
      t.boolean :approved
      t.text :admin_notes
      t.text :images

      t.timestamps
    end
  end
end
