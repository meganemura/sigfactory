# frozen_string_literal: true

models = {
  "Custom" => "def code_for_database = Order.all",
  "Indirect" => "def attribute_for_database(name) = Order.all",
  "Direct" => "def code_for_database = Order.all",
  "Generic" => "def attribute_for_database(name) = Order.all",
  "Included" => "include DatabaseReader",
  "Usual" => "",
  "Other" => "def status_for_database = Order.all"
}
SHOP = {
  "write" => {
    "Steepfile" => "target :app do\n  signature 'sig'\n  check 'app/models/lower.rb', 'app/models/*_ticket.rb'\nend\n",
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "app/models/database_reader.rb" => "module DatabaseReader\n  def attribute_for_database(name) = Order.all\nend\n",
    "app/models/lower.rb" => "module Lower\n  def paid? = 9\nend\n",
    **models.to_h do |name, body|
      ["app/models/#{name.downcase}_ticket.rb", <<~RUBY]
        class #{name}Ticket < ApplicationRecord
          self.table_name = "coupons"
          #{"include Lower" unless %w[Direct Generic Included].include?(name)}
          enum :code, { paid: "a" }
          #{body}
          def sample = #{name}Ticket.new.paid?
        end
      RUBY
    end
  }
}.freeze

CASES = models.keys.zip(%w[nil nil nil nil nil false false]).map do |name, value|
  [name, nil, value, "#{name}Ticket#sample"]
end
