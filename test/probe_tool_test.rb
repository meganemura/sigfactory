# frozen_string_literal: true

require "test_helper"
require "open3"
require "tmpdir"
require "fileutils"

# bin/probe is the research tool that runs soundness probes: it must call a
# type that misses the run-time value a hole, and an untyped or holding one
# not, or every gate that reads it is wrong. Steep only, so the test does
# not depend on scarp's platforms.
class ProbeToolTest < Minitest::Test
  PROBE = File.expand_path("../bin/probe", __dir__)

  # Exercise the child protocol without booting a shop or loading its classes.
  def literal(target, type, expression)
    input = JSON.generate("target" => target, "type" => type, "expression" => expression)
    out, err, status = Open3.capture3(RbConfig.ruby, "-e", "load ARGV.fetch(0); ProbeTool.check_literal", PROBE, stdin_data: input)
    assert status.success?, err
    JSON.parse(out.lines.last).fetch("verdict")
  end

  def test_value_is_bound_to_one_only_for_a_writer_result
    assert_equal "unknown", literal("Box#accept(value)", "Value", ":row")
    assert_equal "unknown", literal("Box#accept(value!)", "Value", "'changed'")
    assert_equal "unknown", literal("Box#accept", "Value", "1")
    assert_equal "unknown", literal("Box#accept", "Value", "Instance[%w[Box Object]]")
    assert_equal "ok", literal("Box#size=", "Value", "1")
    assert_equal "HOLE", literal("Box.size=", "Value", ":row")
    assert_equal "HOLE", literal("Box#size=", "Value", "1.0")
    assert_equal "HOLE", literal("Box#accept", "::Array[Value]", ":row")
    assert_equal "unknown", literal("Box#accept", "::Array[Value]", "[:row]")
    assert_equal "unknown", literal("Box#accept", "Value?", ":row")
    assert_equal "ok", literal("Box#accept", "Value?", "nil")
    assert_equal "unknown", literal("Box#get", "Value?", "Object.new.tap { |x| def x.nil? = true }")
    assert_equal "HOLE", literal("Box#x=", "Value?", "Object.new.tap { |x| def x.nil? = true }")
    assert_equal "HOLE", literal("Box#x=", "[Value]", "[:row]")
    assert_equal "ok", literal("Box#x=", "[Value]", "[1]")
    assert_equal "HOLE", literal("Box#x=", "{ x: Value }", "{x: :row}")
    assert_equal "ok", literal("Box#x=", "{ x: Value }", "{x: 1}")
    assert_equal "HOLE", literal("Box#café=", "Value", ":row")
    assert_equal "HOLE", literal("Box#📦=", "Value", ":row")
    assert_equal "ok", literal("Box.📦=", "Value", "1")
    assert_equal "ok", literal("Box#[]=", "Value", "1")
    assert_equal "unknown", literal("Box#==", "Value", "1")
    assert_equal "ok", literal("Box#get", "::Array[Value]", "[]")
    assert_equal "HOLE", literal("Box#get", "{ x: ::Integer? }", 'Class.new(Hash){ def [](k) = super(k.to_s) }.new.merge!("x" => :row)')
    assert_equal "HOLE", literal("Box#get", "{ ?x: ::Integer }", "Class.new(Hash){ def key?(k) = true }.new(:row)")
    assert_equal "HOLE", literal("Box#get", "::Hash[::Symbol, ::Integer]", "Class.new(Hash){ def [](k) = :row }.new.merge!(x: 1)")
    assert_equal "HOLE", literal("Box#get", "[::Integer]", "Class.new(Array){ def [](i) = :row }.new([1])")
    assert_equal "HOLE", literal("Box#get", "[::Integer]", "Class.new(Array){ def length = 2 }.new([1])")
    assert_equal "HOLE", literal("Box#get", "::Array[::Integer]", "Class.new(Array){ def each; yield :row; end }.new([1])")
    assert_equal "HOLE", literal("Box#get", "::Range[::Integer]", "Class.new(Range){ def begin = :row }.new(1,2)")
    assert_equal "HOLE", literal("Box#get", "::Range[::Integer]", "Class.new(Range){ def end = :row }.new(1,2)")
    view = "Class.new(Array) { def size = 101; def [](i) = @item; def initialize(item) = @item = item }"
    assert_equal "HOLE", literal("Box#get", "::Array[::Integer]", "#{view}.new(:row)")
    assert_equal "ok", literal("Box#get", "::Array[::Integer]", "#{view}.new(1)")
    key_view = "keys = #{view}.new(:x); h = Hash.new(:row); h.define_singleton_method(:keys) { keys }; h"
    assert_equal "HOLE", literal("Box#get", "::Hash[::Symbol, ::Integer]", key_view)
    assert_equal "ok", literal("Box#get", "::Hash[::Symbol, ::Integer]", key_view.sub("new(:row)", "new(1)"))
    large = "Class.new(Array) { def size = 19_999; def [](i) = i.even? ? 1 : :row }.new"
    assert_equal "HOLE", literal("Box#get", "::Array[::Integer]", large)
    assert_equal "unknown", literal("Box#get", "::Array[::Integer]", large.sub(":row", "1"))
    keys = "keys = #{large}; h = Hash.new(1); h.define_singleton_method(:keys) { keys }; h"
    assert_equal "HOLE", literal("Box#get", "::Hash[::Integer, ::Integer]", keys)
    assert_equal "unknown", literal("Box#get", "::Hash[::Integer, ::Integer]", keys.sub(":row", "1"))
    hidden = "h = (1..101).to_h { |i| [i, 1] }; def h.keys = super.tap { |a| def a.each; end }; h"
    assert_equal "ok", literal("Box#get", "::Hash[::Integer, ::Integer]", hidden)
    assert_equal "HOLE", literal("Box#get", "::Hash[::Integer, ::Integer]", "#{hidden}; def h.[](k) = :row; h")
    masked = view.sub("def size", "def respond_to?(*) = false; def size")
    assert_equal "HOLE", literal("Box#get", "::Array[::Integer]", "#{masked}.new(:row)")
    assert_equal "ok", literal("Box#get", "::Array[::Integer]", "#{masked}.new(1)")
    keys_object = "Class.new { def size = 101; def [](i) = :x; def each; end; def respond_to?(*) = false }.new"
    masked_keys = "h = Hash.new(:row); def h.keys = #{keys_object}; h"
    assert_equal "HOLE", literal("Box#get", "::Hash[::Symbol, ::Integer]", masked_keys)
    assert_equal "ok", literal("Box#get", "::Hash[::Symbol, ::Integer]", masked_keys.sub(":row", "1"))
    assert_equal "HOLE", literal("Box#get", "::Array[::Integer]", "#{view.sub('101', '101.0')}.new(:row)")
    assert_equal "ok", literal("Box#get", "::Array[::Integer]", "#{view.sub('101', '101.0')}.new(1)")
    assert_equal "unknown", literal("Box#get", "::Array[::Integer]", "#{view.sub('101', 'Float::INFINITY')}.new(1)")
    stream = "Class.new(Array){ def each; row = [:bad]; yield row; row.clear; end }.new"
    nested = "::Array[::Array[::Integer]]"
    assert_equal "HOLE", literal("Box#get", nested, stream)
    assert_equal "ok", literal("Box#get", nested, stream.sub(":bad", "1"))
    assert_equal "ok", literal("Box#get", "#{nested} | ::Array[::Array[::Symbol]]", stream)
    window = "Class.new(Array){ def size = 101; def [](i); @row&.clear; @row = i == 100 ? [1] : [:bad]; end }.new"
    assert_equal "HOLE", literal("Box#get", nested, window)
    assert_equal "HOLE", literal("Box#get", "::Hash[::Array[::Integer], ::Integer]", "h = Hash.new(1); def h.keys = #{stream}; h")
    shared = "keys = #{view}.new(:x); [Hash.new(1), Hash.new(:row)].each { |h| h.define_singleton_method(:keys) { keys } }"
    assert_equal "HOLE", literal("Box#get", "::Array[::Hash[::Symbol, ::Integer]]", shared)
    subclass = stream.sub("row = [:bad]", "row = Class.new(Array).new([:bad])")
    assert_equal "HOLE", literal("Box#get", nested, subclass)
    assert_equal "ok", literal("Box#get", nested, subclass.sub(":bad", "1"))
    assert_equal "HOLE", literal("Box#get", nested, stream.sub("yield row", "def row.label = :x; yield row"))
    recycled = "Class.new(Array){ def each; row = [1]; yield row; row[0] = :bad; yield row; row.clear; end }.new"
    assert_equal "HOLE", literal("Box#get", nested, recycled)
    changing = "Class.new(Array){ def each; k = []; h = Hash.new(:bad); h[k] = 1; k << 1; yield h; end }.new"
    wrapped = "::Array[::Hash[::Array[::Integer], ::Integer]]"
    assert_equal "HOLE", literal("Box#get", wrapped, changing)
    assert_equal "ok", literal("Box#get", wrapped, changing.sub("yield h", "yield h.rehash"))
    enum = "::Enumerator[::Integer, untyped]"
    repeated = "n=0; e=Enumerator.new { |y| n+=1; y << (n==1 ? 1 : :bad) }; "
    assert_equal "HOLE", literal("Box#get", "::Array[#{enum}]", repeated + "[e,e]")
    assert_equal "HOLE", literal("Box#get", "[#{enum}, #{enum}]", repeated + "[e,e]")
    assert_equal "HOLE", literal("Box#get", "{ x: #{enum}, y: #{enum} }", repeated + "{x: e, y: e}")
    assert_equal "ok", literal("Box#get", "::Hash[::Symbol, #{enum}]", repeated + "{x: e}")
    single = "n=0; e=Enumerator.new { |y| n+=1; raise if n>1; y << 1 }; "
    ["r=[e]; def r.each(&b) = super; r", "r=[e]; def r.[](i) = super; r"].each do |view|
      assert_equal "ok", literal("Box#get", "::Array[#{enum}]", single + view)
    end
    ["h={x:e}; def h.keys = super; h", "h={x:e}; def h.[](k) = super; h"].each do |view|
      assert_equal "ok", literal("Box#get", "::Hash[::Symbol, #{enum}]", single + view)
    end
    assert_equal "HOLE", literal("Box#get", enum, ":bad")
    symbol_stream = "::Enumerator[::Symbol, untyped]"
    ["#{enum} | ::Array[#{symbol_stream}]", "::Array[#{symbol_stream}] | #{enum}", "#{enum} | [#{symbol_stream}]"].each do |element|
      outer_stream = "::Enumerator[#{element}, untyped]"
      assert_equal "ok", literal("Box#get", outer_stream, single + "[e].each")
      assert_equal "ok", literal("Box#get", outer_stream, single.sub("y << 1", "y << :ok") + "[e].each")
      assert_equal "HOLE", literal("Box#get", outer_stream, single.sub("y << 1", "y << 'bad'") + "[e].each")
    end
    queue = "q=[1]; e=Enumerator.new { |y| y << (q.shift || raise) }; "
    [["{ x: ::Array[::Object], ?y: ::Array[#{enum}] }", "{x:[e],y:[e]}"],
     ["[::Array[::Object], ::Array[#{enum}]]", "a=[[e],[e]]; def a.each(&b) = super; a"]].each do |shape, expr|
      assert_equal "ok", literal("Box#get", shape, queue + expr)
      assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + expr)
    end
    nested_stream = "::Array[#{enum}]"
    [["[::Array[::Object], #{nested_stream}]", "[#{nested_stream}]", "[[e],[e]]"],
     ["[::Array[::Object], #{nested_stream}]", "[#{nested_stream}, ::Symbol]", "[[e],[e]]"],
     ["{ x: ::Array[::Object], y: #{nested_stream} }", "{ z: ::Symbol, x: #{nested_stream} }", "{x:[e],y:[e]}"]].each do |shape, other, expr|
      [shape, other].permutation.each do |parts|
        assert_equal "ok", literal("Box#get", parts.join(" | "), queue + expr)
        assert_equal "HOLE", literal("Box#get", parts.join(" | "), queue.sub("[1]", "['bad',1]") + expr)
      end
    end
    ["nil", "::Symbol?", "[]", "::Array[::Symbol]", "::Array[::Symbol | ::String]"].each do |last|
      parts = ["[::Array[::Object], #{nested_stream}]", "[#{nested_stream}, #{last}]"]
      parts.permutation.each do |order|
        assert_equal "ok", literal("Box#get", order.join(" | "), queue + "[[e],[e]]")
        assert_equal "HOLE", literal("Box#get", order.join(" | "), queue.sub("[1]", "['bad',1]") + "[[e],[e]]")
      end
    end
    tags = "{ z: :tag, x: #{nested_stream} } | { x: ::Array[::Object], y: #{nested_stream} }"
    assert_equal "HOLE", literal("Box#get", tags, queue.sub("[1]", "['bad',1]") + "{x:[e],y:[e]}")
    ["[::Array[#{symbol_stream}], ::Object]", "[#{nested_stream}, :stop]"].each do |other|
      ["[::Array[::Object], #{nested_stream}]", other].permutation.each do |parts|
        assert_equal "ok", literal("Box#get", parts.join(" | "), queue + "[[e],[e]]")
        assert_equal "HOLE", literal("Box#get", parts.join(" | "), queue.sub("[1]", "['bad',1]") + "[[e],[e]]")
      end
    end
    mixed = ["[::Array[::Object], #{nested_stream}]", "[::Array[#{symbol_stream}], ::Object]"]
    ["nil", "::String", "::Array[::Integer]"].each do |extra|
      [mixed + [extra], [extra] + mixed.reverse].each do |parts|
        assert_equal "ok", literal("Box#get", parts.join(" | "), queue + "[[e],[e]]")
        assert_equal "HOLE", literal("Box#get", parts.join(" | "), queue.sub("[1]", "['bad',1]") + "[[e],[e]]")
      end
    end
    [mixed.last, "::Array[::Array[#{symbol_stream}]]"].each do |other|
      inner = "#{mixed.first} | #{other}"
      [[inner, "[[e],[e]]"], ["[#{inner}] | []", "[[[e],[e]]]"]].each do |shape, expr|
        assert_equal "ok", literal("Box#get", shape, queue + expr)
        assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + expr)
      end
    end
    ["::Object | ::Array[#{enum}]", "::Array[#{enum}] | ::Object", "::Object | [#{enum}]"].each do |element|
      shape = "[::Enumerator[#{element}, untyped], #{enum}]"
      assert_equal "ok", literal("Box#get", shape, queue + "[[e].each,e]")
      assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + "[[e].each,e]")
    end
    [["::Array[::Object]", "::Array[#{enum}]", "[[e],e]"],
     ["::Hash[::Symbol, ::Object]", "::Hash[::Symbol, #{enum}]", "[{x:e},e]"]].each do |simple, deep, expr|
      [simple, deep].permutation.each do |parts|
        shape = "[#{parts.join(' | ')}, #{enum}]"
        assert_equal "ok", literal("Box#get", shape, queue + expr)
        assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + expr)
      end
    end
    [["::Range[::Object?]", "(e..)"], ["::Enumerator[::Object, untyped]", "[e].each"],
     ["::Enumerator[untyped, ::Object]", "Enumerator.new { e }"]].each do |wide, expr|
      [wide, wide.sub("::Object", enum)].permutation.each do |parts|
        shape = "[#{parts.join(' | ')}, #{enum}]"
        assert_equal "ok", literal("Box#get", shape, queue + "[#{expr},e]")
        assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + "[#{expr},e]")
      end
    end
    [["top", "e"], ["::BasicObject", "e"], ["::Object | nil", "e"],
     ["::Array[::Object]", "[e]"], ["[::Object]", "[e]"], ["{ x: ::Object }", "{x:e}"]].each do |wide, item|
      narrow = wide.sub(/::Object|top|::BasicObject/, enum)
      [wide, narrow].permutation.each do |pair|
        arms = pair.map { |element| "::Enumerator[#{element}, untyped]" }
        shape = "[#{arms.join(' | ')}, #{enum}]"
        expr = "[[#{item}].each,e]"
        assert_equal "ok", literal("Box#get", shape, queue + expr)
        assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + expr)
      end
    end
    ["::Object", "::Kernel", "::Enumerable[untyped]", "::Object & ::Object"].each do |broad|
      a = "::Enumerator[#{broad}, ::Array[::Object]]"
      b = "::Enumerator[#{enum}, ::String]"
      [a, b].permutation.each do |parts|
        shape = "[#{parts.join(' | ')}, #{enum}]"
        assert_equal "ok", literal("Box#get", shape, queue + "[[e].each,e]")
        assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + "[[e].each,e]")
      end
    end
    uncertain = "::Enumerator[::Object, ::String] | ::Enumerator[#{enum}, untyped]"
    assert_equal "unknown", literal("Box#get", uncertain, queue + "[e].each")
    ["{ ?x: #{enum} }", "::Hash[::Symbol, #{enum}]"].each do |wide|
      a = "::Enumerator[#{wide}, ::Object]"
      ["untyped", "::Integer"].each do |first|
        shape = "[#{a} | ::Enumerator[#{first}, #{enum}], #{enum}]"
        expr = "[Enumerator.new { |y| y << {}; e },e]"
        assert_equal "ok", literal("Box#get", shape, queue + expr)
        assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + expr)
      end
    end
    ["::Object | #{enum}", "::Object | [#{enum}]"].each do |wide|
      shape = "[::Enumerator[#{wide}, ::Array[::Object]] | ::Enumerator[#{enum}, ::String], #{enum}]"
      assert_equal "ok", literal("Box#get", shape, queue + "[[e].each,e]")
      assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + "[[e].each,e]")
    end
    separate = "q=[1]; e=-> { Enumerator.new { |y| y << (q.shift || raise) } }; "
    [["{ x: ::Array[::Object], ?y: ::Array[#{enum}] }", "::Hash[::Symbol, ::Integer]", "{x:[e.call],y:[e.call]}"],
     ["[::Array[::Object], ::Array[#{enum}]]", "::Array[::Integer]", "a=[[e.call],[e.call]]; def a.each(&b) = super; a"]].each do |shape, other, expr|
      [shape, other].permutation.each do |parts|
        assert_equal "ok", literal("Box#get", parts.join(" | "), separate + expr)
        assert_equal "HOLE", literal("Box#get", parts.join(" | "), separate.sub("[1]", "['bad',1]") + expr)
      end
    end
    ["::Object", "untyped"].each do |scalar|
      [["{ x: #{scalar}, ?y: #{enum} }", "{x:e,y:e}"],
       ["[#{scalar}, #{enum}]", "a=[e,e]; def a.each(&b) = super; a"]].each do |shape, expr|
        assert_equal "ok", literal("Box#get", shape, queue + expr)
        assert_equal "HOLE", literal("Box#get", shape, queue.sub("[1]", "['bad',1]") + expr)
      end
    end
    [
      ["::Array[::Integer]", "[#{enum}]", "::Array[#{symbol_stream}]", "[e]"],
      ["::Hash[::Symbol, ::Integer]", "{ x: #{enum} }", "::Hash[::Symbol, #{symbol_stream}]", "{x:e}"]
    ].each do |bad, good, extra, expression|
      [ [bad, good, extra], [good, extra, bad] ].each do |parts|
        assert_equal "ok", literal("Box#get", parts.join(" | "), queue + expression)
        assert_equal "HOLE", literal("Box#get", parts.join(" | "), queue.sub("[1]", "['bad',1]") + expression)
      end
    end
    [
      ["::Array[::Array[::String]]", "[::Array[::Integer]]", "[r]"],
      ["::Hash[::Symbol, ::Array[::String]]", "{ x: ::Array[::Integer] }", "{x:r}"]
    ].each do |collection_type, structural, container|
      [collection_type, structural].permutation.each do |parts|
        expr = "r=[]; def r.each; yield :bad; end; " + container
        assert_equal "HOLE", literal("Box#get", parts.join(" | "), expr)
        assert_equal "ok", literal("Box#get", parts.join(" | "), expr.sub(":bad", "2"))
      end
    end
    ["a", "h=Hash.new(1); h.define_singleton_method(:keys){a}; h"].each do |container|
      type = container == "a" ? "::Array[::Integer]" : "::Hash[::Integer, ::Integer]"
      ["undef_method :[]", "def [](i) = raise(IndexError)", "def [](i) = raise(ArgumentError)"].each do |body|
        expr = "a=Class.new(Array){ #{body} }.new([:bad]); " + container
        assert_equal "HOLE", literal("Box#get", type, expr)
        assert_equal "unknown", literal("Box#get", type, expr.sub(":bad", "1"))
      end
      ["clear; 1", "fill(1); 1"].product([1, 100]).each do |body, size|
        expr = "a=Class.new(Array){ def [](i); #{body}; end }.new(#{size},:bad); " + container
        assert_equal "HOLE", literal("Box#get", type, expr)
        assert_equal "ok", literal("Box#get", type, expr.sub(":bad", "1"))
      end
      ["clear", "fill(1); super", "raise"].each do |body|
        expr = "a=Class.new(Array){ def each; #{body}; end }.new(101,:bad); " + container
        assert_equal "HOLE", literal("Box#get", type, expr)
        assert_equal(body == "raise" ? "unknown" : "ok", literal("Box#get", type, expr.sub(":bad", "1")))
      end
      fallback = "undef_method :[]; def method_missing(name, *) = (name == :[] ? first : super)"
      assert_equal "ok", literal("Box#get", type, "a=Class.new(Array){ #{fallback} }.new([1]); " + container)
    end
    [['"x"', "String"], ["1", "Integer"]].product(["", "?"]).each do |(key, klass), optional|
      parts = ["::Hash[::#{klass}, ::Integer]", "{ #{optional}#{key} => #{enum} }", "::Hash[::#{klass}, #{symbol_stream}]"]
      [parts, parts.reverse].each do |order|
        expr = queue + "{#{key}=>e}"
        assert_equal "ok", literal("Box#get", order.join(" | "), expr)
        assert_equal "HOLE", literal("Box#get", order.join(" | "), expr.sub("[1]", "['bad',1]"))
      end
    end
    [["[1,e]", "[::Integer, #{enum}]"], ["[e,1]", "[#{enum}, ::Integer]"]].each do |array, tuple|
      expr = queue + "a=#{array}; def a.each(&b) = reverse_each(&b); a"
      parts = ["::Array[::Integer]", tuple, "::Array[#{symbol_stream}]"]
      [parts, parts.reverse].each do |order|
        assert_equal "ok", literal("Box#get", order.join(" | "), expr)
        assert_equal "HOLE", literal("Box#get", order.join(" | "), expr.sub("[1]", "['bad',1]"))
      end
    end
    normalized = queue + "h={'x'=>e}; def h.[](k) = super(k.to_s); def h.key?(k) = super(k.to_s); h"
    ["", "?"].each do |optional|
      parts = ["::Hash[::String, ::Integer]", "{ #{optional}:x => #{enum} }", "::Hash[::String, #{symbol_stream}]"]
      [parts, parts.reverse].each do |order|
        assert_equal "ok", literal("Box#get", order.join(" | "), normalized)
        assert_equal "HOLE", literal("Box#get", order.join(" | "), normalized.sub("[1]", "['bad',1]"))
      end
    end
    ["Hash.new(e)", "Hash.new { |h,k| h.fetch(k.to_s) }"].each do |constructor|
      expr = queue + "h=#{constructor}; h['x']=e; h"
      parts = ["::Hash[::String, ::Integer]", "{ x: #{enum} }", "::Hash[::String, #{symbol_stream}]"]
      [parts, parts.reverse].each do |order|
        assert_equal "ok", literal("Box#get", order.join(" | "), expr)
        assert_equal "HOLE", literal("Box#get", order.join(" | "), expr.sub("[1]", "['bad',1]"))
      end
      assert_equal "ok", literal("Box#get", "{ ?x: #{enum} }", expr.sub("[1]", "['bad']"))
    end
    transient_array = "r=[[:start],:x]; def r.each; first.replace([1]); yield first; first.replace([:bad]); yield last; end; r"
    transient_hash = "r={x:[:start],y: :x}; def r.keys; fetch(:x).replace([1]); super; end; " \
                     "def r.[](k); fetch(:x).replace([:bad]) if k==:y; super; end; r"
    [
      ["::Array[::Array[::Integer]]", "[::Array[::Integer], ::Symbol]", transient_array],
      ["::Hash[::Symbol, ::Array[::Integer]]", "{ x: ::Array[::Integer], y: ::Symbol }", transient_hash]
    ].each do |collection_type, structural, expression|
      assert_equal "HOLE", literal("Box#get", "#{collection_type} | #{structural}", expression)
      assert_equal "ok", literal("Box#get", "#{collection_type} | #{structural}", expression.sub(":bad", "2"))
    end
    delegates = "r=[[e]]; def r.each(&b) = super; def r.[](i) = super; r"
    assert_equal "ok", literal("Box#get", "::Array[::Array[#{enum}]]", single + delegates)
    keys_view = "def h.keys = super.tap { |r| def r.each(&b) = super }; h"
    assert_equal "ok", literal("Box#get", "::Hash[::Symbol, ::Array[#{enum}]]", single + "h={x:[e]}; " + keys_view)
    lookup = "q=[1]; h={x:1}; h.define_singleton_method(:[]){|k| q.shift || raise}; " + keys_view
    assert_equal "ok", literal("Box#get", "::Hash[::Symbol, ::Integer]", lookup)
    assert_equal "HOLE", literal("Box#get", "::Hash[::Symbol, ::Integer]", lookup.sub("[1]", "[:bad]"))
    broken = "r=[]; def r.each; yield :bad; raise; end; r"
    assert_equal "HOLE", literal("Box#get", "::Array[::Integer]", broken)
    outer = "r=[h]; def r.each(&b) = super; def r.[](i) = super; r"
    assert_equal "ok", literal("Box#get", "::Array[::Range[#{enum}?]]", single + "h=(e..); " + outer)
    [
      ["{ x: ::Integer }", "h={x:1}; h.define_singleton_method(:[]) { |k| q.shift || raise }"],
      ["[::Integer]", "h=[1]; h.define_singleton_method(:[]) { |i| q.shift || raise }"],
      ["::Array[::Integer]", "h=[1]; h.define_singleton_method(:[]) { |i| q.shift || raise }"],
      ["::Array[::Integer]", "h=[1]; h.define_singleton_method(:each) { |&b| b.call(q.shift || raise) }"],
      ["::Hash[::Symbol, ::Integer]", "h={x:1}; h.define_singleton_method(:keys) { q.shift || raise; [:x] }"],
      ["::Range[::Integer]", "h=(1..2).dup; h.define_singleton_method(:begin) { q.shift || raise }"]
    ].each do |inner, setup|
      assert_equal "ok", literal("Box#get", "::Array[#{inner}]", "q=[1]; #{setup}; " + outer)
    end
    callback = "r=[1]; k=Object.new; k.define_singleton_method(:hash){r.replace([:bad]); 42}; h={k=>r}; r.replace([1]); h"
    assert_equal "HOLE", literal("Box#get", "::Hash[::Object, ::Array[::Integer]]", callback)
    assert_equal "ok", literal("Box#get", "::Hash[::Object, ::Array[::Integer]]", callback.sub(":bad", "1"))
    changing_index = "n = 0; r = [1]; r.define_singleton_method(:[]) { |i| n += 1; n == 1 ? 1 : :bad }; [r,r]"
    assert_equal "HOLE", literal("Box#get", "[[::Integer], [::Integer]]", changing_index)
    raised = "[Enumerator.new { raise 'unused' }]"
    assert_equal "ok", literal("Box#get", "::Array[::Object] | ::Array[#{enum}]", raised)
    assert_equal "ok", literal("Box#get", "::Array[#{enum}] | ::Array[::Object]", raised)
    arrays = "::Hash[::Symbol, ::Array[::Integer]]"
    replaced = "h = {x: [1]}; def h.[](k); super.replace([:bad]); end; h"
    assert_equal "HOLE", literal("Box#get", arrays, replaced)
    assert_equal "ok", literal("Box#get", arrays, replaced.sub(":bad", "1"))
    assert_equal "HOLE", literal("Box#get", arrays, "h = {x: [1]}; def h.keys; values.first.replace([:bad]); super; end; h")
    mutable_key = "h = {[1] => 1}.compare_by_identity; def h.keys; super.first.replace([:bad]); super; end; h"
    assert_equal "HOLE", literal("Box#get", "::Hash[::Array[::Integer], ::Integer]", mutable_key)
    twice = "q = [1, :bad]; h = Hash.new { q.shift }; def h.keys = [:x, :x]; h"
    assert_equal "HOLE", literal("Box#get", "::Hash[::Symbol, ::Integer]", twice)
    assert_equal "ok", literal("Box#get", "::Hash[::Symbol, ::Integer]", twice.sub(":bad", "2"))
    lazy_hash = "Class.new(Hash){ def keys = super.lazy }.new"
    integers = "::Hash[::Symbol, ::Integer]"
    assert_equal "ok", literal("Box#get", integers, lazy_hash)
    assert_equal "ok", literal("Box#get", integers, "#{lazy_hash}.merge!(x: 1)")
    assert_equal "HOLE", literal("Box#get", integers, "#{lazy_hash}.merge!(x: :row)")
    extra_key = "h = {x: 1}; def h.keys = super.tap { |keys| def keys.each; yield :missing; end }; h"
    assert_equal "HOLE", literal("Box#get", integers, extra_key)
    once_keys = "h = {x: 1}; def h.keys; raise if @read; @read = true; super.lazy; end; h"
    assert_equal "ok", literal("Box#get", "::Hash[::Symbol, Value] | #{integers}", once_keys)
    keyed = "::Hash[::Array[::Integer], ::Integer]"
    changed = "k = []; h = Hash.new(:row); h[k] = 1; k << 2; h"
    assert_equal "HOLE", literal("Box#get", keyed, changed)
    assert_equal "ok", literal("Box#get", keyed, "#{changed}.rehash")
    identical = "a = []; b = []; h = {}.compare_by_identity; h[a] = 1; h[b] = 2; h"
    assert_equal "ok", literal("Box#get", keyed, identical)
    assert_equal "HOLE", literal("Box#get", keyed, "#{identical}.define_singleton_method(:[]) { |k| k.equal?(b) ? :row : 1 }; h")
    assert_equal "ok", literal("Box#get", "::array[Value]", "[]")
    assert_equal "ok", literal("Box#get", "::hash[Value, Value]", "{}")
    assert_equal "ok", literal("Box#get", "::range[Value | ::Integer]", "1..2")
    assert_equal "unknown", literal("Box#get", "::array[Value]", "[1]")
    assert_equal "ok", literal("Box#get", "::Range[Value | ::Integer]", "1..2")
    assert_equal "ok", literal("Box#get", "::Range[Value?]", "nil..nil")
    assert_equal "unknown", literal("Box#get", "::Range[Value]", "1..2")
    assert_equal "ok", literal("Box#get", "::Enumerator[Value | ::Integer, untyped]", "[1].each")
    assert_equal "ok", literal("Box#get", "::Enumerator[Value, untyped]", "[].each")
    assert_equal "ok", literal("Box#get", "::Enumerator[bool, Value | ::Array[bool]]", "[false].each")
    assert_equal "ok", literal("Box#get", "::Enumerator[nil, Value | ::Array[nil]]", "[nil].each")
    assert_equal "HOLE", literal("Box#get", "::Enumerator[::Integer, Value | ::String]", "Enumerator.new { |y| y.yield(1, false); 'end' }")
    assert_equal "HOLE", literal("Box#get", "::Enumerator[Value | ::Integer, ::String]", "1.step")
    assert_equal "ok", literal("Box#get", "::Enumerator[Value | ::Integer, bot]", "1.step")
    assert_equal "ok", literal("Box#get", "::Enumerator[Value | ::Integer, untyped]", "Enumerator.new { |y| 10_000.times { y << 1 } }")
    assert_equal "ok", literal("Box#get", "::Enumerator[Value | ::Integer]", "[1].each")
    assert_equal "unknown", literal("Box#get", "::Enumerator[Value]", "[1].each")
    assert_equal "HOLE", literal("Box#get", "::Enumerator[::Integer, ::Array[Value]]", "1.step")
    assert_equal "unknown", literal("Box#get", "::Enumerator[::Integer, Value]", "1.step")
    once = "n = 0; Enumerator.new { |y| n += 1; raise if n > 1; y << 1 }"
    loose = "::Enumerator[Value, untyped]"
    exact = "::Enumerator[::Integer, untyped]"
    assert_equal "ok", literal("Box#get", "#{loose} | #{exact}", once)
    assert_equal "ok", literal("Box#get", "#{exact} | #{loose}", once)
    assert_equal "ok", literal("Box#get", "::Array[#{loose}] | ::Array[#{exact}]", "[(#{once})]")
    assert_equal "ok", literal("Box#get", "::Enumerator[Value | ::Integer, untyped]", "1.step")
    assert_equal "ok", literal("Box#get", "::Enumerator[Value | ::Integer, untyped]", "n = 0; Enumerator.new { |y| n += 1; raise if n > 1; y << 1 }")
    assert_equal "unknown", literal("Box#get", "::Enumerator[Value, untyped]", "[1].each")
    assert_equal "HOLE", literal("Box#get", "::Enumerator[Value, ::Symbol]", "[1].each")
    assert_equal "ok", literal("Box#get", "[Value | ::Symbol]", "[:row]")
    assert_equal "unknown", literal("Box#get", "[Value | ::Symbol]", "[2]")
    assert_equal "ok", literal("Box#get", "{ x: Value | ::Symbol }", "{x: :row}")
    assert_equal "ok", literal("Box#get", "[Value?]", "[nil]")
    assert_equal "ok", literal("Box#get", "[::Array[Value]]", "[[]]")
    assert_equal "HOLE", literal("Box#get", "[Value, ::Symbol]", "[2, 3]")
    assert_equal "ok", literal("Box#size=", "::Array[Value]", "[1]")
    assert_equal "HOLE", literal("Box#size=", "::Array[Value]", "[:row]")
    assert_equal "HOLE", literal("Box#get", "::Hash[::Symbol, Value]", "{2=>3}.tap { |h| def h.each; end }")
    assert_equal "unknown", literal("Box#get", "::Array[Value]", "[2].tap { |a| def a.each; end }")
    assert_equal "unknown", literal("Box#get", "::Hash[::Symbol, Value]", "{a: 1}")
    assert_equal "HOLE", literal("Box.café=", "Value", ":row")
    assert_equal "HOLE", literal("Box#accept(value)", "::Integer", ":row")
    assert_equal "ok", literal("Box#accept(value)", "Value | ::String", "'changed'")
    assert_equal "unknown", literal("Box#accept(value)", "Value | ::String", ":row")
    assert_equal "ok", literal("Box#accept", "::Value", "Instance[%w[Value Object]]")
  end

  def test_a_new_hole_fails_even_when_the_base_had_no_signature
    Dir.mktmpdir do |dir|
      code = File.join(dir, "code")
      FileUtils.mkdir_p(File.join(code, "exe"))
      %w[lib Gemfile.lock].each { File.symlink(File.expand_path("../#{it}", __dir__), File.join(code, it)) }
      # Only the head writes a type for get. The observed value is a string.
      File.write(File.join(code, "exe/sigfactory"), <<~RUBY)
        File.write("lib/probe.rb", "class Q; def get = 1; end") if File.exist?("lib/probe.rb")
        load #{File.expand_path("../exe/sigfactory", __dir__).inspect}
      RUBY
      env = { "SIGFACTORY_PROBE_CACHE" => dir }
      out, status = Open3.capture2e(env, RbConfig.ruby, PROBE, "--checker", "steep", "--sigfactory", code,
                                    "--base", "HEAD", "--new-holes", "-e", "class Q; end", "-x", "'s'")
      assert_match(/base error; now HOLE/, out)
      assert_match(/1 new HOLE or error/, out)
      assert_equal 1, status.exitstatus
    end
  end

  def probe(source, expression)
    Open3.capture2e(RbConfig.ruby, PROBE, "--checker", "steep", "-j", "2", "-e", source, "-x", expression)
  end

  def test_a_type_that_misses_the_value_is_a_hole
    # The write comes from outside the text, which body inference takes as
    # a closed world, so the type stays a hole a probe must report.
    out, status = probe(%(class Q\n  def initialize = @h = { "a" => 1 }\n  def get = @h["b"]\nend\n), %(q = Q.new; q.instance_variable_get(:@h)["b"] = "s"; q.get))
    refute status.success?, out
    assert_match(/^HOLE    steep inline: ::Integer \| nil  \(run time: "s"\)$/, out)
  end

  def test_a_type_that_holds_the_value_is_ok
    out, status = probe(%(class Q\n  def get = [1, nil].sample\nend\n), "Q.new.get")
    assert status.success?, out
    assert_match(/^ok      steep inline: ::Integer \| nil/, out)
  end

  # A folder of the gate holds files of other forms; they are named and
  # skipped, and a case whose target the signatures lack says so.
  def test_a_file_of_another_form_is_skipped_by_name
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "notes_cases.rb"), "HELPERS = 1\n")
      File.write(File.join(dir, "hash_cases.rb"), %(CASES = { "a" => "class C; end" }\n))
      File.write(File.join(dir, "cases.rb"), %(CASES = [["k", "class Q\n  def get = 1\nend\n", "Q.new.get"], ["t", "class C\n  def x = 1\nend\n", "C.new.x"]]\n))
      out, = Open3.capture2e(RbConfig.ruby, PROBE, "--checker", "steep", dir)
      assert_match(%r{skipped .*notes_cases\.rb: sets no CASES}, out)
      assert_match(%r{skipped .*hash_cases\.rb: CASES is not a list}, out)
      assert_match(/^ok      steep .*k: ::Integer/, out)
      assert_match(/^error   steep .*t: .*no class ::Q in the signatures/, out)
    end
  end

  # Against a base, only a verdict that moved is printed, and a second run
  # on the same commit reads its rows from the cache. A value such as
  # RUBY_VERSION hangs on the Ruby that ran the case, so another Ruby, here
  # this one under another name, reads none of them and keeps its own.
  def test_a_base_prints_only_changed_verdicts
    Dir.mktmpdir do |dir|
      cache = File.join(dir, "rows")
      other = File.join(dir, "other.rb")
      File.write(other, %(Object.send(:remove_const, :RUBY_DESCRIPTION)\nRUBY_DESCRIPTION = "ruby 0.0"\n))
      env = { "SIGFACTORY_PROBE_CACHE" => cache }
      args = [PROBE, "--checker", "steep", "--base", "HEAD", "-e", "class Q\n  def get = 1\nend\n", "-x", "Q.new.get"]
      kept = [[], [], ["-r", other]].map do |first|
        out, status = Open3.capture2e(env, RbConfig.ruby, *first, *args)
        assert status.success?, out
        assert_match(/^1 rows, 0 changed: 0 new HOLE or error, 0 gone; base has 0 HOLE or error$/, out)
        Dir[File.join(cache, "*.json")].size
      end
      assert_equal [1, 1, 2], kept
    end
  end

  # A singleton target reads the class's own method, and a source under
  # sig/ is the project's own signature file, not Ruby to load.
  def test_a_singleton_target_and_a_signature_file
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "cases.rb"), <<~'RUBY')
        CASES = [
          ["s", "class C\n  def self.x = 1\nend\n", "C.x", "C.x"],
          ["g", { "probe.rb" => "class C\n  def y = @y\nend\n", "sig/c.rbs" => "class C\n  def y: () -> Integer\nend\n" }, "C.new.y", "C#y"]
        ]
      RUBY
      out, = Open3.capture2e(RbConfig.ruby, PROBE, "--checker", "steep", dir)
      assert_match(/^ok      steep .*s: ::Integer  \(run time: 1\)$/, out)
      assert_match(/^HOLE    steep .*g: ::Integer  \(run time: nil\)$/, out)
    end
  end

  # A folder's .probeignore drops the files a converted copy stands in for,
  # and a case file's own locals do not reach the reader's.
  def test_a_probeignore_drops_listed_files
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "old"))
      File.write(File.join(dir, "old/cases.rb"), %(CASES = [["x", "class Q\\n  def get = 1\\nend\\n", "Q.new.get"]]\n))
      File.write(File.join(dir, "new_cases.rb"), %(file = 1\nholder = 2\nCASES = [["y", "class Q\\n  def get = 1\\nend\\n", "Q.new.get"]]\n))
      File.write(File.join(dir, ".probeignore"), "# converted\nold/*.rb\n")
      out, status = Open3.capture2e(RbConfig.ruby, PROBE, "--checker", "steep", dir)
      assert status.success?, out
      assert_match(/skipped 1 files listed in .*\.probeignore/, out)
      assert_match(/^ok      steep .*y: ::Integer/, out)
      refute_match(/ x: /, out)
    end
  end

  # --all reads the folder the environment names, runs its prepare script
  # first, and compares with a base.
  def test_all_reads_the_gate_folder
    Dir.mktmpdir do |dir|
      Dir.mktmpdir do |cache|
        File.write(File.join(dir, "source.txt"), %(CASES = [["p", "class Q\\n  def get = 1\\nend\\n", "Q.new.get"]]\n))
        File.write(File.join(dir, ".probe-prepare.rb"), %(File.write(File.join(__dir__, "made_cases.rb"), File.read(File.join(__dir__, "source.txt")))\n))
        env = { "SIGFACTORY_PROBE_GATE" => dir, "SIGFACTORY_PROBE_CACHE" => cache }
        out, status = Open3.capture2e(env, RbConfig.ruby, PROBE, "--checker", "steep", "--all", "--base", "HEAD")
        assert status.success?, out
        assert File.exist?(File.join(dir, "made_cases.rb")), out
        assert_match(/^1 rows, 0 changed/, out)
      end
    end
  end

  # Shards deal the cases round robin, so N machines run every case once.
  def test_shards_deal_the_cases_round_robin
    Dir.mktmpdir do |dir|
      rows = (0..2).map { %([#{"c#{it}".inspect}, "class Q\n  def get = #{it}\nend\n", "Q.new.get"]) }
      File.write(File.join(dir, "cases.rb"), "CASES = [#{rows.join(", ")}]\n")
      outs = %w[0/2 1/2].map { Open3.capture2e(RbConfig.ruby, PROBE, "--checker", "steep", "--shard", it, dir).first }
      assert_equal [%w[c0 c2], %w[c1]], outs.map { it.scan(/^ok +steep (c\d):/).flatten.sort }, outs.join
    end
  end

  # A case that holds here cannot be a new hole, so with --new-holes its base
  # is not run. Its base is still compared where a row of it was kept, and
  # the base of a case that is a hole here always runs.
  def test_new_holes_runs_the_base_only_where_a_case_is_a_hole_here
    Dir.mktmpdir do |dir|
      held = %(["held", "class Q\\n  def get = 1\\nend\\n", "Q.new.get"])
      hole = %(["hole", "class Q\\n  def get = 1\\nend\\n", "'s'"])
      File.write(File.join(dir, "cases.rb"), "CASES = [#{held}, #{hole}]\n")
      # The code that runs here is in no commit, so none of its rows is kept
      # and the base finds only its own.
      Dir.mktmpdir do |cache|
        code = File.join(cache, "code")
        FileUtils.mkdir_p(code)
        %w[lib exe Gemfile.lock].each { File.symlink(File.expand_path("../#{it}", __dir__), File.join(code, it)) }
        env = { "SIGFACTORY_PROBE_CACHE" => cache }
        args = [RbConfig.ruby, PROBE, "--checker", "steep", "--sigfactory", code, "--base", "HEAD", dir]
        out, status = Open3.capture2e(env, *args, "--new-holes")
        assert status.success?, out
        assert_match(/^2 rows, 0 changed: 0 new HOLE or error, 0 gone; base has 1 HOLE or error$/, out)
        assert_match(/^1 rows hold here and were not run on the base$/, out)
        out, = Open3.capture2e(env, *args)
        assert_match(/^2 rows, 0 changed/, out)
        out, = Open3.capture2e(env, *args, "--new-holes")
        assert_match(/^0 rows hold here and were not run on the base$/, out)
      end
    end
  end

  # The cases are children of one loaded process, and none sees what another
  # one defined, nor takes the process with it when it ends.
  def test_a_case_leaves_nothing_to_the_next_one
    Dir.mktmpdir do |dir|
      rows = [
        ["first", "class Q\n  Kept = 1\n  def get = 1\nend\n", "Q.new.get"],
        ["again", "class Q < String\n  def get = defined?(Kept).nil?\nend\n", "Q.new.get"],
        ["ends", "class Q\n  def get = 1\nend\n", "exit!(0)"],
        ["after", "class Q\n  def get = 2\nend\n", "Q.new.get"]
      ]
      File.write(File.join(dir, "cases.rb"), "CASES = #{rows.inspect}\n")
      out, = Open3.capture2e(RbConfig.ruby, PROBE, "--checker", "steep", "-j", "1", dir)
      assert_equal %w[ok:first ok:again error:ends ok:after], out.scan(/^(\w+) +steep (\w+):/).map { _1.join(":") }, out
    end
  end

# A case of the shop reads the type the rounds decided in a booted copy,
# and checks the value the case recorded against it.
def test_a_shop_case_reads_the_rounds_of_a_copy
  Shop.require!(self)
  Dir.mktmpdir do |dir|
    shop = %(SHOP = { "write" => { "app/models/probe_box.rb" => "class ProbeBox\n  def get = 1\nend\n" } }.freeze\n)
    File.write(File.join(dir, "shop_cases.rb"), shop + %(CASES = [["held", nil, "1", "ProbeBox#get"], ["missed", nil, "'s'", "ProbeBox#get"], ["none", nil, "1", "ProbeBox#nothing"], ["ancestor", nil, "Instance[%w[Integer Comparable Object]]", "ProbeBox#get"], ["stranger", nil, "Instance[%w[ProbeBox Object]]", "ProbeBox#get"]].freeze\n))
    out, = Open3.capture2e(RbConfig.ruby, PROBE, "--checker", "steep", dir)
    assert_match(/^ok      steep held: ::Integer/, out)
    # An app's value is written as its ancestors, read by name.
    assert_match(/^ok      steep ancestor: ::Integer  \(run time: #<Integer>\)/, out)
    assert_match(/^HOLE    steep stranger: ::Integer  \(run time: #<ProbeBox>\)/, out)
    assert_match(/^HOLE    steep missed: ::Integer  \(run time: "s"\)/, out)
    assert_match(/^error   steep none: .*no row ProbeBox#nothing/, out)
  end
end
end
