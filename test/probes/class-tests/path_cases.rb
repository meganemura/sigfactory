# frozen_string_literal: true

# The class used in the guard comes from the receiver's ancestors.
tests = [
  "return v if v.is_a?(TYPE); nil",
  "return v if v.instance_of?(TYPE); nil",
  "return v if v.kind_of?(TYPE); nil",
  "case v; when TYPE then v; end",
  "return v if TYPE === v; nil"
]
CASES = tests.product(["include", "prepend"], ["File::Stat", "::File::Stat", "(File)::Stat", "(::File)::Stat"]).map do |body, mix, type|
  guard = body.sub("TYPE", type)
  code = "module Types; module File; class Stat; end; end; end; class Q; #{mix} Types; def get(v); #{guard}; end; end"
  argument = type.delete("()") == "File::Stat" ? "Types::File::Stat.new" : "File.stat('.')"
  ["#{mix} #{guard}", code, "Q.new.get(#{argument})"]
end.freeze
