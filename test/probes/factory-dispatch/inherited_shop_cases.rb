# frozen_string_literal: true

# Each method belongs to the parent. Calling it on the child in the shop
# returned 7 for the replaced strategies and a Customer for the others.
families = {
  "Plain" => "",
  "Local" => "private def create(*) = 7",
  "Mixed" => "include OtherStrategy",
  "Extended" => "def self.create(*) = 7",
  "Prepended" => "prepend OtherStrategy"
}
source = +"class OrderExamples; end\nmodule OtherStrategy; def create(*) = 7; end\n"
cases = []
families.each do |family, override|
  singleton = family == "Extended"
  parent = "#{family}Orders"
  source << "class #{parent}\n  #{singleton ? 'extend' : 'include'} FactoryBot::Syntax::Methods\n"
  %w[create_list create_pair build_list build_pair].each do |name|
    args = name.end_with?("_list") ? ":customer, 2" : ":customer"
    source << "  def #{'self.' if singleton}get_#{name} = #{name}(#{args}).fetch(1)\n"
    value = !override.empty? && name.start_with?("create") ? "7" : "Instance[%w[Customer]]"
    cases << ["#{family} #{name}", nil, value, "#{parent}#{singleton ? '.' : '#'}get_#{name}"]
  end
  source << "end\nclass Special#{parent} < #{parent}\n  #{override}\nend\n"
end

SHOP = {
  "write" => {
    "test/factories/customers.rb" => <<~RUBY,
      FactoryBot.define do
        factory :customer do
          name { "Ann" }
          email { "ann@example.com" }
        end
      end
    RUBY
    "config/initializers/factories.rb" => "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n",
    "app/services/order_examples.rb" => source
  }
}.freeze
CASES = cases.freeze
