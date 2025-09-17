class CreateServices < ActiveRecord::Migration[7.2]
  def change
    create_table :services do |t|
      t.references :service_provider, null: false, foreign_key: true
      t.string :name
      t.text :description
      t.string :category
      t.integer :duration
      t.decimal :price
      t.boolean :active
      t.string :image

      t.timestamps
    end
  end
end
