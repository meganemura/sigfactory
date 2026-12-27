# frozen_string_literal: true

# The class used in the guard comes from the receiver's ancestors.
tests = [
  "return v if v.is_a?(TYPE); nil",
  "return v if v.instance_of?(TYPE); nil",
  "return v if v.kind_of?(TYPE); nil",
  "case v; when TYPE then v; end",
  "return v if TYPE === v; nil",
  "case v; in TYPE then v; else nil; end"
]
declarations = {
  "nested" => "module Types; class String; end; end",
  "qualified" => "module Types; end; class Types::String; end"
}
CASES = declarations.flat_map do |label, source|
  tests.product(["String", "::String"]).map do |body, type|
    guard = body.sub("TYPE", type)
    code = "#{source}; class Q; prepend Types; def get(v); #{guard}; end; end"
    argument = type == "String" ? "Types::String.new" : '"tea"'
    ["#{label} #{guard}", code, "Q.new.get(#{argument})"]
  end
end.freeze
