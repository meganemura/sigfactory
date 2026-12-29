# frozen_string_literal: true

# The class used in the guard comes from the receiver's ancestors.
tests = [
  "return v if v.is_a?(TYPE); nil",
  "return v if v.instance_of?(TYPE); nil",
  "return v if v.kind_of?(TYPE); nil",
  "case v; when TYPE then v; end",
  "return v if TYPE === v; nil"
]
CASES = tests.product(["include", "prepend"], ["String", "::String"]).map do |body, mix, type|
  guard = body.sub("TYPE", "((#{type}))")
  code = "module Types; class String; end; end; class Q; #{mix} Types; def get(v); #{guard}; end; end"
  argument = type == "String" ? "Types::String.new" : '"tea"'
  ["#{mix} #{guard}", code, "Q.new.get(#{argument})"]
end.freeze
