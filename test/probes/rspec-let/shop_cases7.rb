# A memoized helper of RSpec (let) replaced from outside its file by a def
# in a hook of the configuration: the hook's block runs by instance_exec,
# so the def makes a method of that one example's object.
# The value is what rspec-core 3.13 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "spec/rails_helper.rb" => <<~RUBY,
      require "rspec/rails"
      RSpec.configure do |config|
        config.before { def x = "d" }
      end
    RUBY
    "spec/models/probe_spec.rb" => <<~RUBY
      require "rails_helper"

      RSpec.describe "k1" do
        let(:x) { 1 }
        it { x }
      end
    RUBY
  }
}.freeze
CASES = [
  ["K1 config.before def", nil, "\"d\"", "Sigfactory::Specs::Group*L3#x"]
].freeze
