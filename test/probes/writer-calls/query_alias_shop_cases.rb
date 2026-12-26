# frozen_string_literal: true

# In Shop, each query returns a row containing a string under the completed
# column name. Only the seed method writes to the attribute directly.
changes = {
  "Box" => "other = sql\n  other << 'box'",
  "Tray" => "finish(sql)",
  "Tin" => "[sql].first << 'tin'",
  "Crate" => "sql << 'crate'",
  "Bin" => "other << 'bin'",
  "Chest" => nil
}
files = changes.to_h do |name, change|
  key = name.downcase
  source = <<~RUBY
    # frozen_string_literal: false
    class #{name} < ApplicationRecord
      self.table_name = "orders"

      def size_#{key}=(value)
        @size_#{key} = value
      end

      def read_size = @size_#{key}

      def seed
        self.size_#{key} = 1
      end
  RUBY
  source << "  def self.finish(str) = str << 'tray'\n" if name == "Tray"
  if change
    source << <<~RUBY.gsub(/^(?=.)/, "  ")
      def self.make
        #{name == "Bin" ? "other = " : ""}sql = "select 'red' as size_"
        #{change}
        row = connection.exec_query(sql).first
        #{name}.new(row)
      end
    RUBY
  end
  ["app/models/#{key}.rb", source + "end\n"]
end
SHOP = { "write" => files }.freeze
CASES = changes.keys.map do |name|
  if name == "Chest"
    ["Chest.new.tap(&:seed).read_size", nil, "1", "Chest#read_size"]
  else
    ["#{name}.make.read_size", nil, '"red"', "#{name}#read_size"]
  end
end.freeze
