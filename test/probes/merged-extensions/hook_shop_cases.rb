# frozen_string_literal: true
# The module defines a method on each relation as it extends one.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/parcel.rb" => <<~'RUBY',
      class Parcel < ApplicationRecord
        self.table_name = "orders"
      end
    RUBY
    "app/models/shopper.rb" => <<~'RUBY',
      class Shopper < ApplicationRecord
        self.table_name = "customers"
        scope :named, -> { where.not(name: "") }
        has_many :parcels, foreign_key: :customer_id, extend: ParcelNames
      end
    RUBY
    "app/models/desk.rb" => <<~'RUBY',
      class Desk
        def merged = Shopper.all.merge(Shopper.new.parcels.order(:id))
        def cut = Shopper.all.merge(Shopper.new.parcels.order(:id)).limit(1)
        def named = Shopper.all.merge(Shopper.new.parcels.order(:id)).named
      end
    RUBY
    "app/models/parcel_names.rb" => <<~'RUBY'
      module ParcelNames
        def self.extended(relation) = relation.define_singleton_method(:limit) { |*| 7 }
        def heavy = where(id: 1)
      end
    RUBY
  }
}.freeze
CASES = [
  ["cut", nil, "7", "Desk#cut"]
].freeze
