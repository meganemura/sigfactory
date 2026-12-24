# frozen_string_literal: true

# The options go into an object of the app, whose `[]=` runs the writer that
# the option names.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/parcel_label.rb" => "class ParcelLabel\n  attr_accessor :depth\n  def initialize = self.depth = 1\n  def []=(name, value)\n    { depth: ->(it) { self.depth = it } }.fetch(name).call(value)\n  end\nend\n",
    "script/labels" => "#!/usr/bin/env ruby\nrequire \"optparse\"\nlabel = ParcelLabel.new\nOptionParser.new { |o| o.on(\"--depth D\") }.parse!([\"--depth\", \"a\"], into: label)\n"
  }
}.freeze
CASES = [["CO options written into an object", nil, "\"a\"", "ParcelLabel#depth"]].freeze
