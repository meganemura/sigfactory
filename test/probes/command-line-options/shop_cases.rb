# frozen_string_literal: true

# A script reads its options into a hash of its own, so it writes to no object
# of the app, though it spells the name of an attribute.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/parcel_label.rb" => "class ParcelLabel\n  attr_accessor :depth\n  def initialize = self.depth = 1\nend\n",
    "script/labels" => "#!/usr/bin/env ruby\nrequire \"optparse\"\noptions = { depth: \"a\" }\nparser = OptionParser.new { |o| o.on(\"--depth D\") { options[:depth] = it } }\nparser.parse!\n"
  }
}.freeze
CASES = [["CO a reader with a hash of its own", nil, "1", "ParcelLabel#depth"]].freeze
