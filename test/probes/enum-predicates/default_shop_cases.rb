# frozen_string_literal: true

SHOP = {
  "write" => {
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "app/models/flag.rb" => "class Flag\n  def ==(other) = 43\nend\n",
    "app/models/display.rb" => "module Display\n  def shown = paid?\nend\n",
    "app/models/pass.rb" => <<~CODE,
      class Pass < ApplicationRecord
        self.table_name = "orders"
        enum :status, { pending: "pending", paid: "paid" }, default: Flag.new
        def predicate = Pass.new.paid?
        def value = Pass.new.status
      end
    CODE
    "app/models/shown_pass.rb" => <<~CODE,
      class ShownPass < ApplicationRecord
        self.table_name = "orders"
        include Display
        enum :status, { pending: "pending", paid: "paid" }, default: Flag.new
      end
    CODE
    "app/models/plain_pass.rb" => <<~CODE
      class PlainPass < ApplicationRecord
        self.table_name = "orders"
        enum :status, { pending: "pending", paid: "paid" }, default: "pending"
        def predicate = PlainPass.new.paid?
        def value = PlainPass.new.status
      end
    CODE
  }
}.freeze

CASES = [
  ["predicate inside a concern", nil, "43", "Display#shown"],
  ["predicate on a new record", nil, "43", "Pass#predicate"],
  ["object default", nil, "class Flag; def ==(other) = 43; end; Flag.new", "Pass#value"],
  ["ordinary predicate", nil, "false", "PlainPass#predicate"],
  ["ordinary default", nil, '"pending"', "PlainPass#value"]
].freeze
