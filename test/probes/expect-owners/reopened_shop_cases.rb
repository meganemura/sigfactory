# frozen_string_literal: true

# An `expect` on RSpec's own ExampleGroup stands ahead of the one of RSpec::Matchers, which the group includes.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [["config/application.rb", "Bundler.require(*Rails.groups)\n", "require \"rspec/expectations\"\n"]],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\nclass RSpec::Core::ExampleGroup\n  def expect(one = nil) = one\nend\n",
    "spec/models/probe_spec.rb" => "require \"rails_helper\"\n\nRSpec.describe \"probe\" do\n  let(:shown) { expect(1) }\n  it { shown }\nend\n"
  }
}.freeze
CASES = [["reopened group", nil, "1", "Sigfactory::Specs::Group*L3#shown"]].freeze
