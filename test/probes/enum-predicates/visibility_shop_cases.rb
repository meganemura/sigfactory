# frozen_string_literal: true

models = {
  "Hidden" => "undef_method :paid?\n  def method_missing(name, ...) = name == :paid? ? 71 : super",
  "Secret" => "private :paid?\n  def method_missing(name, ...) = name == :paid? ? 72 : super",
  "Restricted" => "protected :paid?\n  def method_missing(name, ...) = name == :paid? ? 73 : super",
  "Local" => "after_initialize { singleton_class.send(:private, :paid?) }\n  def method_missing(name, ...) = name == :paid? ? 47 : super",
  "Single" => "after_initialize { def self.method_missing(name, ...); name == :paid? ? 52 : super; end; singleton_class.send(:private, :paid?) }",
  "Assigned" => "after_initialize { self.code = :paid }",
  "EmptyHook" => "after_initialize { nil }",
  "Fallback" => "def method_missing(name, ...) = name == :unknown ? 42 : super",
  "Usual" => ""
}
SHOP = {
  "write" => {
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "app/models/lower.rb" => "module Lower\n  def paid? = 9\nend\n",
    "app/models/outside.rb" => "class Outside\n  def call = RestrictedTicket.new.paid?\nend\n",
    **models.to_h do |name, body|
      ["app/models/#{name.downcase}_ticket.rb", <<~RUBY]
        class #{name}Ticket < ApplicationRecord
          self.table_name = "coupons"
          include Lower
          enum :code, { paid: "a" }
          #{body}
          def sample = #{name}Ticket.new.paid?
          def safe = #{name}Ticket.new&.paid?
          def listed = [#{name}Ticket.new].first.paid?
        end
      RUBY
    end
  }
}.freeze

CASES = models.keys.zip(%w[71 72 false 47 52 true false false false]).map do |name, value|
  [name, nil, value, "#{name}Ticket#sample"]
end + [
  ["private with safe navigation", nil, "72", "SecretTicket#safe"],
  ["private through a list", nil, "72", "SecretTicket#listed"],
  ["protected from outside", nil, "73", "Outside#call"]
]
