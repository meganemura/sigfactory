# frozen_string_literal: true

# A folder of the path that is left again leads to a file that no reader of the
# code opens.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/dotted_crate.rb" => "class DottedCrate\n  def title = \"a\"\n  def self.read\n    ERB.new(File.read(\"config/../tmp/moved.yml\")).result\n  end\nend\n",
    "config/moved.yml" => "a: 1\n",
    "tmp/moved.yml" => "<% DottedCrate.define_method(\"ti\" + \"tle\") { 1 } %>\n"
  }
}.freeze
CASES = [["after a template in a folder above", nil, "1", "DottedCrate#title"]].freeze
