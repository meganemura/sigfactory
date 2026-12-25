# frozen_string_literal: true

require "test_helper"

# A spec that sends each verb of a `let`, beside a booted copy of the shop.
class LetNamesShopTest < Minitest::Test
  SPEC = "spec/requests/signed_spec.rb"

  def spec(more = "") = "RSpec.shared_examples(\"signed\") do\n  before { send(verb, \"/orders\") }\nend\nRSpec.describe(\"orders\") do\n  let(:verb) { \"get\" }\n  it_behaves_like(\"signed\")\n  #{more}\nend\n"

  def test_such_a_send_defines_nothing
    Shop.require!(self)
    Dir.mktmpdir do |top|
      dir = File.join(top, "shop")
      FileUtils.mkdir_p(dir)
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      Probe.write(dir, "app/models/greets.rb", "class Greets\n  def greeting = \"Dear\"\nend\n")
      Probe.write(dir, SPEC, spec)
      assert_equal "::String", greeting(dir)
      # Code that may give the example another method of the name.
      ["define_method(ENV[\"NAME\"]) { ENV[\"VERB\"] }", "let(:verb) { ENV[\"VERB\"] }"].each do |more|
        Probe.write(dir, SPEC, spec(more))
        assert_nil greeting(dir), more
      end
      Probe.write(dir, SPEC, spec)
      Probe.write(dir, "spec/support/late.rb", "module Late\n  def let(name) = define_method(name) { ENV[\"VERB\"] }\nend\n")
      assert_nil greeting(dir)
    end
  end

  def greeting(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods").find { _1["owner"] == "::Greets" && _1["name"] == "greeting" }&.fetch("type")
  end
end
