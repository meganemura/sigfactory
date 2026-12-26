# frozen_string_literal: true

# The same constructor under the original name and a second name.
models = %w[Box Crate Chest].to_h do |name|
  key = name.downcase
  body = <<~RUBY
    class #{name} < ApplicationRecord
      self.table_name = "orders"

      def size_#{key}=(value)
        @size_#{key} = value
      end

      def read_size = @size_#{key}

      def seed
        self.size_#{key} = 1
      end
      #{name == "Crate" ? "def self.make(row) = new(**row)" : ""}
    end
  RUBY
  ["app/models/#{key}.rb", body]
end
models["app/models/lid.rb"] = <<~RUBY
  Lid = Box
  class Lid
    def self.make(row) = new(**row)
  end
RUBY
SHOP = { "write" => models }.freeze
CASES = [
  ['Lid.make(size_box: "red").read_size', nil, '"red"', "Box#read_size"],
  ['Crate.make(size_crate: "red").read_size', nil, '"red"', "Crate#read_size"],
  ["Chest.new.tap(&:seed).read_size", nil, "1", "Chest#read_size"]
].freeze
