# frozen_string_literal: true
# The association's block replaces a method of a relation, and the merge brings it along.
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
        has_many :parcels, foreign_key: :customer_id do
          def limit(*) = 7
        end
      end
    RUBY
    "app/models/desk.rb" => <<~'RUBY'
      class Desk
        def merged = Shopper.all.merge(Shopper.new.parcels.order(:id))
        def cut = Shopper.all.merge(Shopper.new.parcels.order(:id)).limit(1)
        def named = Shopper.all.merge(Shopper.new.parcels.order(:id)).named
      end
    RUBY
  }
}.freeze
CASES = [
  ["cut", nil, "7", "Desk#cut"]
].freeze
