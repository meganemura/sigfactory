# frozen_string_literal: true

ActiveRecord::Schema[8.1].define(version: 1) do
  create_table :customers, id: :uuid do |t|
    t.string :name, null: false
    t.string :email, null: false
    t.date :birthday
    t.inet :last_address
    t.jsonb :preferences
    t.boolean :active, default: true, null: false
  end
  create_table :orders, id: :uuid do |t|
    t.uuid :customer_id, null: false
    t.string :reference, null: false
    t.datetime :starts_at, null: false
    t.datetime :ends_at, null: false
    t.string :note
    t.integer :shipping_cents, null: false, default: 0
  end
  create_table :invoice_lines do |t|
    t.references :order, type: :uuid, null: false, foreign_key: true
    t.string :product, null: false
    t.integer :quantity, null: false
    t.integer :unit_price_cents, null: false
  end
end
