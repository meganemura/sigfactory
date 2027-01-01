# frozen_string_literal: true

# The enum casts the default when a record is created. A constant can
# change between boot and that first read.
examples = {
  "Label" => ['(LABEL = +"paid")', 'LABEL.replace("other")', '"other"'],
  "Stored" => ['(CODE = +"P")', 'CODE.replace("other")', '"other"'],
  "Frozen" => ['"paid".freeze', 'nil', '"paid"'],
  "Symbol" => [':paid', 'nil', '"paid"']
}
SHOP = {"write" => {
  "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
  **examples.to_h do |name, (value, change, _)|
    ["app/models/#{name.downcase}_ticket.rb", <<~CODE]
      class #{name}Ticket < ApplicationRecord
        self.table_name = "orders"
        enum :status, { paid: "P", due: "D" }, default: #{value}
        def self.change_default = #{change}
        def read_value
          #{name}Ticket.change_default
          #{name}Ticket.new.status
        end
      end
    CODE
  end
}}.freeze
CASES = examples.map { |name, (_, _, actual)| [name, nil, actual, "#{name}Ticket#read_value"] }.freeze
