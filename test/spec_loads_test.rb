# frozen_string_literal: true

require "test_helper"
require "sigfactory/spec_loads"

# What runs ahead of a spec file's groups, read from the texts alone.
class SpecLoadsTest < Minitest::Test
  def loads(texts, options: "")
    Sigfactory::SpecLoads.new(texts.keys.sort, options: options) { texts.fetch(_1) }
  end

  def seen(texts, path = "spec/a_spec.rb", **) = loads(texts, **).then { [_1.files(path).to_a.sort - [path], _1.features(path).to_a.sort] }

  def test_the_helpers_a_file_requires_and_what_they_require
    texts = {
      "spec/a_spec.rb" => "require \"rails_helper\"\nrequire \"crate/rspec\"\n",
      "spec/b_spec.rb" => "require \"spec_helper\"\n",
      "spec/rails_helper.rb" => "require \"spec_helper\"\nrequire_relative \"support/desk\"\nrequire \"rspec/rails\"\n",
      "spec/spec_helper.rb" => "require \"rspec/core\"\nrequire \"rails_helper\" if ENV[\"RAILS\"]\n",
      "spec/support/desk.rb" => ""
    }
    assert_equal [%w[spec/rails_helper.rb spec/spec_helper.rb spec/support/desk.rb], %w[crate/rspec rspec/core rspec/rails]], seen(texts)
    assert_equal [%w[spec/spec_helper.rb], %w[rspec/core]], seen(texts, "spec/b_spec.rb")
    assert_equal [%w[spec/rails_helper.rb spec/spec_helper.rb spec/support/desk.rb], %w[crate/rspec rspec/core rspec/rails]],
                 seen(texts, "spec/b_spec.rb", options: "--color\n-r rails_helper --require=crate/rspec\n")
  end

  def test_the_options_of_rspec
    required = ->(text) { Sigfactory::SpecLoads.required(text) }
    assert_equal %w[a b c d], required.call("--require a -r b\n--format doc\n-rc\n--require=d\n")
    # A tag may leave the lines after it out.
    assert_equal [], required.call("<% if false %>\n--require rails_helper\n<% end %>\n")
    assert_equal [], required.call("# --require a\n<%= \"--require a\" %>\n")
    assert_equal [], required.call("--require 'a\n")
  end

  def test_a_require_that_may_not_run_first_is_left_out
    helper = { "spec/helper.rb" => "require \"crate/rspec\"\n" }
    [
      "RSpec.describe \"a\" do\nend\nrequire \"helper\"\n",
      "return if ENV[\"CI\"]\nrequire \"helper\"\n",
      "require \"helper\" unless ENV[\"CI\"]\n",
      "begin\n  require \"helper\"\nrescue LoadError\nend\n",
      "name = \"helper\"\nrequire name\n",
      "require \"\#{name}\"\n"
    ].each { |text| assert_equal [[], []], seen(helper.merge("spec/a_spec.rb" => text)), text }
  end

  def test_a_name_that_two_folders_hold_gives_nothing
    texts = { "spec/a_spec.rb" => "require \"desk\"\n", "spec/desk.rb" => "require \"x\"\n", "lib/desk.rb" => "require \"y\"\n" }
    assert_equal [[], []], seen(texts)
    assert_equal [%w[lib/desk.rb], %w[y]], seen(texts.reject { |path, _| path == "spec/desk.rb" })
  end

  def test_the_paths_and_the_patterns_a_file_spells
    desks = { "spec/support/desk.rb" => "", "spec/support/deep/lamp.rb" => "", "spec/other.rb" => "" }
    both = %w[spec/support/deep/lamp.rb spec/support/desk.rb]
    {
      "Dir[Rails.root.join(\"spec/support/**/*.rb\")].each { |f| require f }" => both,
      "Dir[Rails.root.join(\"spec\", \"support\", \"**\", \"*.rb\")].sort.each { |f| require f }" => both,
      "Rails.root.glob(\"spec/support/**/*.rb\").sort_by(&:to_s).each { |f| require f }" => both,
      "Dir.glob(\"./spec/support/*.rb\").sort.each { require _1 }" => %w[spec/support/desk.rb],
      "Dir[File.join(__dir__, \"support\", \"**\", \"*.rb\")].each { require it }" => both,
      "Dir[\"\#{File.dirname(__FILE__)}/support/**/*.rb\"].each(&method(:require))" => both,
      "Dir[File.expand_path(\"support/{desk,none}.rb\", __dir__)].each { |f| require f }" => %w[spec/support/desk.rb],
      "require File.expand_path(\"../support/desk\", __FILE__)" => %w[spec/support/desk.rb],
      "require Rails.root.join(\"spec/other\")" => %w[spec/other.rb],
      "require \"./spec/other\"" => %w[spec/other.rb],
      # Not each file, not the file itself, or not a pattern the text spells.
      "Dir[\"spec/support/**/*.rb\"].reject { |f| f[/desk/] }.each { |f| require f }" => [],
      "Dir[\"spec/support/**/*.rb\"].each { |f| require f if f[/desk/] }" => [],
      "Dir[\"spec/support/**/*.rb\"].each { |f| require File.basename(f) }" => [],
      "Dir[\"spec/support/**/*.rb\"].each { |f| puts f }" => [],
      "Dir[\"spec/support/**/*.rb\", base: \"x\"].each { |f| require f }" => [],
      "Dir[ENV[\"SUPPORT\"]].each { |f| require f }" => []
    }.each { |text, files| assert_equal [files, []], seen(desks.merge("spec/a_spec.rb" => text)), text }
  end
end
