# frozen_string_literal: true

# The generated builder accepts attributes that never appear in a direct write.
# A singleton alias can replace a method supplied by a concern.
SHOP = {
  "write" => {
    "app/models/box.rb" => <<~RUBY,
      class Box < ApplicationRecord
        self.table_name = "orders"

        def size_box=(value)
          @size_box = value
        end

        def read_size = @size_box

        def seed
          self.size_box = 1
        end
      end
    RUBY
    "app/models/box_desk.rb" => <<~RUBY,
      class BoxDesk < ApplicationRecord
        self.table_name = "customers"
        has_one :box, foreign_key: :customer_id

        def make(row) = send("build_" + "box", row)
      end
    RUBY
    "app/models/labelled_item.rb" => <<~RUBY,
      module LabelledItem
        extend ActiveSupport::Concern

        class_methods do
          def label = 1
        end
      end
    RUBY
    "app/models/parcel.rb" => <<~RUBY,
      class Parcel
        include LabelledItem
        singleton_class.alias_method :label, :name

        def self.read_label = label
      end
    RUBY
    "app/models/ticket.rb" => <<~RUBY
      class Ticket
        include LabelledItem

        def self.read_label = label
      end
    RUBY
  }
}.freeze

CASES = [
  ['BoxDesk.new.make({"size_box" => "red"}).read_size', nil, '"red"', "Box#read_size"],
  ["Parcel.read_label after aliasing name", nil, '"Parcel"', "Parcel.read_label"],
  ["Ticket.read_label without an alias", nil, "1", "Ticket.read_label"]
].freeze
