# frozen_string_literal: true
# The code extends a relation in place, and a merge copies the module.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/parcel_limit.rb" => <<~'RUBY',
      module ParcelLimit
        def limit(*) = 7
      end
    RUBY
    "app/models/parcel.rb" => <<~'RUBY',
      class Parcel < ApplicationRecord
        self.table_name = "orders"
      end
    RUBY
    "app/models/shopper.rb" => <<~'RUBY',
      class Shopper < ApplicationRecord
        self.table_name = "customers"

        has_many :parcels, foreign_key: :customer_id 
      end
    RUBY
    "app/models/desk.rb" => <<~'RUBY',
      class Desk
        def cut
          all = Shopper.new.parcels.order(:id)
          all.extending!(ParcelLimit)
          Shopper.all.merge(all).limit(1)
        end
      end
    RUBY
    "app/services/swap.rb" => <<~'RUBY'
      class Swap
        def go
          nil
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["merge, plain changed in place", nil, "7", "Desk#cut"]
].freeze
