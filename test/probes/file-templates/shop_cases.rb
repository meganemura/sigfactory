# frozen_string_literal: true

# A script runs a settings file whose tag runs another file of the app. Both
# hold values alone, so neither replaces a method.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/nested_crate.rb" => "class NestedCrate\n  def title = \"a\"\nend\n",
    "config/nested.yml" => "<% path = Rails.env.test? ? nil : 1 %>\n<%\n  own = if ENV[\"HOSTED\"]\n    File.join(__dir__, \"nested.hosted.yml\")\n  else\n    File.join(__dir__, \"nested.own.yml\")\n  end\n%>\n<%= ERB.new(File.read(own)).result %>\n",
    "config/nested.own.yml" => "name: <%= ENV[\"NAME\"] %>\n",
    "bin/nested" => "#!/usr/bin/env ruby\nrequire_relative \"../config/environment\"\nputs YAML.load(ERB.new(File.read(\"config/nested.yml\")).result)\n"
  }
}.freeze
CASES = [["beside a template that runs another", nil, "\"a\"", "NestedCrate#title"]].freeze
