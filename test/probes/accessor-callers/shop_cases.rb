# The booted control needs the actual writer flag and the unsaved receiver.
# Keep the fixture's schema but only the two models and their base.
FIXTURE = File.expand_path("../../fixture/shop", __dir__)
FILES = Dir.glob("{app,test,config/initializers}/**/*.rb", base: FIXTURE).to_h { [_1, ""] }
OMIT = FILES.keys.grep(%r{^app/}) - %w[app/models/application_record.rb app/models/customer.rb app/models/order.rb]
SHOP = {
  "insert" => [["config/application.rb", "    overrides =", "    #{OMIT.inspect}.each { |path| Rails.autoloaders.main.ignore(root.join(path)) }\n"]],
  "write" => FILES.merge(
    "config/sigfactory.rb" => "",
    "sig/rails.rbs" => File.read(File.expand_path("../../support/rails.rbs", __dir__)),
    "app/models/application_record.rb" => File.read(File.join(FIXTURE, "app/models/application_record.rb")),
    "app/models/order.rb" => "class Order < ApplicationRecord\n  attr_accessor :editor\nend\n",
    "app/models/customer.rb" => <<~RUBY
      class Customer < ApplicationRecord
        def label
          item = Order.new
          item.editor = "west"
          item.editor
        end
      end
    RUBY
  )
}.freeze
# Order.new.editor and Customer.new.label in the booted copy.
CASES = [
  ["Before a writer call", nil, "nil", "Order#editor"],
  ["After a writer call", nil, '"west"', "Order#editor"]
].freeze
