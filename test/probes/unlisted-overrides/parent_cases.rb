# frozen_string_literal: true
CASES = {
 "indexed parent" => "class B < [A][0]",
 "hash parent" => "class B < {key: A}[:key]",
 "index method" => "class Pick; def self.[](n) = A; end\nclass B < Pick[:one]",
 "fetch" => "class B < [A].fetch(0)",
 "struct then" => "class B < Struct.new(:x).then { A }",
 "alias struct" => "P = Struct.new(:x).then { A }\nclass B < P",
 "literal parent" => "class B < A",
 "unrelated" => "class B < Object"
}.map do |name, decl|
  src = "class A\n  def title = 't'\n  def label = title\nend\n#{decl}\n  def title = 1\nend\n"
  [name,src,name == "unrelated" ? "A.new.label" : "B.new.label","::A#label"]
end
