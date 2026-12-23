class Boom < StandardError
  def self.exception(text = nil, item:) = ($got = item; new(text))
end
begin; raise Boom, "m", item: "s"; rescue Boom, ArgumentError => e; p e, $got; end
begin; raise Boom.new, item: "s"; rescue Boom, ArgumentError,TypeError => e; p e; end
L = Data.define(:a) do
  def initialize(a:) = (($seen ||= []) << a; super)
end
L.new(a: 1).with(a: :odd); L.new(2); L[3]; p $seen
class M; def method_missing(n, item:) = p(item); def respond_to_missing?(*) = true; end
M.new.foo(item: 3)
class I; def initialize_copy(o, item: 0) = p(item); end
I.new.clone(freeze: true)
S = Struct.new(:a, keyword_init: true) { def initialize(a:) = (p([:s, a]); super) }
S.new(a: 1); S[a: 2]
class E; include Enumerable; def each(item: 1) = yield(item); end
p E.new.each_slice(2).to_a, E.new.min_by { 1 }
class X; def to_proc(a:) = 1; def coerce(a:)=1; end
class Sub2; def self.inherited(k, item:) = p(item); end
begin; Class.new(Sub2); rescue ArgumentError => e; p e.message; end
