# frozen_string_literal: true
# The association only adds a name that nothing answers, and a merge gives the receiver's relation.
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
          def heavy = where(id: 1)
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
  ["merged", nil, "Instance[%w[Shopper::ActiveRecord_Relation ActiveRecord::Relation]]", "Desk#merged"],
  ["cut", nil, "Instance[%w[Shopper::ActiveRecord_Relation ActiveRecord::Relation]]", "Desk#cut"],
  ["named", nil, "Instance[%w[Shopper::ActiveRecord_Relation ActiveRecord::Relation]]", "Desk#named"]
].freeze
