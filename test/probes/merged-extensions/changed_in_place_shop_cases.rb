# frozen_string_literal: true
# A method of the association's module extends the relation it runs on.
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

        has_many :parcels, foreign_key: :customer_id , extend: ParcelNames
      end
    RUBY
    "app/models/desk.rb" => <<~'RUBY',
      class Desk
        def cut
          all = Shopper.new.parcels.order(:id)
          all.heavy
          Shopper.all.merge(all).limit(1)
        end
      end
    RUBY
    "app/services/swap.rb" => <<~'RUBY',
      class Swap
        def go
          nil
        end
      end
    RUBY
    "app/models/parcel_names.rb" => <<~'RUBY'
      module ParcelNames
        def heavy = extending!(ParcelLimit)
      end
    RUBY
  }
}.freeze
CASES = [
  ["merge, changed in place", nil, "7", "Desk#cut"]
].freeze
