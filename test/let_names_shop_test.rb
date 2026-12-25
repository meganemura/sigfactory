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

  # A Binding writes a local by its name, and what `let` makes is a method. So
  # the send still runs `get` alone, and a private method of another name has
  # only the callers that the checker sees.
  def test_a_binding_in_another_file_leaves_the_names
    Shop.require!(self)
    Dir.mktmpdir do |top|
      dir = File.join(top, "shop")
      FileUtils.mkdir_p(dir)
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      Probe.write(dir, "app/models/greets.rb", "class Greets\n  def greeting = tidy(\"Dear\", 1)\n\n  private\n\n  def tidy(word, size) = word * size\nend\n")
      Probe.write(dir, "app/models/bound.rb", "class Bound\n  def keep(name, value) = binding.local_variable_set(name, value)\nend\n")
      Probe.write(dir, SPEC, spec)
      assert_equal "::String", taken(dir)
      Probe.write(dir, SPEC, spec.sub("send(verb,", "send(ENV[\"VERB\"],"))
      assert_nil taken(dir)
    end
  end

  # What the private method's first parameter takes.
  def taken(dir)
    greeting(dir)
    JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("parameters").find { _1["owner"] == "::Greets" && _1["parameter"] == "word" }&.fetch("type")
  end

  def greeting(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods").find { _1["owner"] == "::Greets" && _1["name"] == "greeting" }&.fetch("type")
  end
end
