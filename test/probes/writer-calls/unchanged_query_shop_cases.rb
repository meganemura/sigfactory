# frozen_string_literal: true

# The query string is used once. Its row can write id but not size.
SHOP = { "write" => { "app/models/packet.rb" => <<~RUBY } }.freeze
  class Packet < ApplicationRecord
    self.table_name = "orders"

    def size_packet=(value)
      @size_packet = value
    end

    def read_size = @size_packet

    def seed
      self.size_packet = 1
    end

    def self.make
      sql = "select 42 as id"
      row = connection.exec_query(sql).first
      Packet.new(row)
    end
  end
RUBY
CASES = [
  ["Packet.make.read_size", nil, "nil", "Packet#read_size"],
  ["Packet.new.tap(&:seed).read_size", nil, "1", "Packet#read_size"]
].freeze
