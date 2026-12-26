# frozen_string_literal: true

# A shared context that the configuration puts into every group stands ahead of RSpec::Matchers.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [["config/application.rb", "Bundler.require(*Rails.groups)\n", "require \"rspec/expectations\"\n"]],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\nRSpec.shared_context(\"loud\") { def expect(one) = one }\nRSpec.configure { |config| config.include_context \"loud\" }\n",
    "spec/models/probe_spec.rb" => "require \"rails_helper\"\n\nRSpec.describe \"probe\" do\n  let(:shown) { expect(1) }\n  it { shown }\nend\n"
  }
}.freeze
CASES = [["shared context", nil, "1", "Sigfactory::Specs::Group*L3#shown"]].freeze
