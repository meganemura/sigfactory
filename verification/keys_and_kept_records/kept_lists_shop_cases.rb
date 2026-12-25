# frozen_string_literal: true

# A local that `||=` writes with an object that holds a list, or is one. The list gets a String behind the write. The first four are
# the same with a plain write, so that a row says whether `||=` loses what a plain write keeps.
WAYS = {
  "holder" => ["ListKeeper#{"%s"}.new", "one.rows << note\n    one.rows.last"], "alias" => ["ListKeeper#{"%s"}.new", "rows = one.rows\n    rows << note\n    one.rows.last"],
  "struct" => ["PairKeeper#{"%s"}.new([1])", "one.rows << note\n    one.rows.last"], "own" => ["RowList#{"%s"}.new([1])", "one << note\n    one.last"],
  "given" => ["ListKeeper#{"%s"}.new", "fill%s(one, note)\n    one.rows.last"], "writer" => ["ListKeeper#{"%s"}.new", "one.one = note\n    one.one"]
}.freeze
rows = %w[= ||=].flat_map { |sign| WAYS.map { |name, (made, body)| ["#{name} #{sign}", sign, made, body] } }
bodies = rows.map.with_index { |(_, sign, made, body), at| "  def list#{at}(note)\n    one #{sign} #{made.gsub("%s", at.to_s)}\n    #{body.gsub("%s", at.to_s)}\n  end\n  private def fill#{at}(one, note) = one.rows << note\n" }
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => {
    "app/models/list_reader.rb" => "class ListReader\n#{bodies.join}end\n",
    **rows.each_index.flat_map do |at|
      [["app/models/list_keeper#{at}.rb", "class ListKeeper#{at}\n  attr_reader :rows\n  attr_accessor :one\n  def initialize\n    @rows = [1]\n    @one = 1\n  end\nend\n"], ["app/models/pair_keeper#{at}.rb", "PairKeeper#{at} = Struct.new(:rows)\n"], ["app/models/row_list#{at}.rb", "class RowList#{at} < Array\nend\n"]]
    end.to_h
  }
}.freeze
CASES = rows.map.with_index { |(name, *), at| [name, nil, "\"x\"", "ListReader#list#{at}"] }.freeze
