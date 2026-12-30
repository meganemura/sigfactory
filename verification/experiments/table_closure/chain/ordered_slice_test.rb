# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "ordered_slice"

class OrderedSliceTest < Minitest::Test
  def read(expr)
    tree = Prism.parse("def run(flag); #{expr}; end")
    assert tree.success?
    d = tree.value.statements.body.first
    flow = Chain::OrderedSlice.analyze(d)
    flow&.values&.fetch(d.body.body.last,nil)&.map { |v| v.respond_to?(:type) ? v.type : v }&.to_set
  end

  def test_order
    assert_equal Set[:integer_node],read("x=''; save(x=1,x); x")
    assert_equal Set[:integer_node,:string_node],read("x=''; flag&.save(x=1); x")
    assert_equal Set[:string_node],read("x=1; [x, x='']; x")
    assert_equal Set[:string_node],read("x=1; {a: (x='')}; x")
    assert_equal Set[:integer_node,:nil],read("save(x=1) if flag; x")
    assert_equal Set[:unknown],read("x=1; save { x='unsafe' }; x")
    assert_nil read("x=1; binding; x")
  end

  def test_fields
    assert_equal Set[:integer_node],read("@x=1; @x")
    assert_equal Set[:integer_node,:string_node],read("if flag; @x=1; else; @x=''; end; @x")
    assert_includes read("@x=1 if flag; @x"),:unknown
    assert_equal Set[:unknown],read("@x=1; other.change; @x")
    assert_equal Set[:integer_node],read("@x=1; x=@x; other.change; x")
  end
  OUT = "m:::Shop#run"
  ARG = "p:::Shop#run(x)"
  def trial(body,callee: "nil",late: Set.new,input: nil)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      file = "/app/shop.rb"
      File.write(root+file,"class Shop\n def run(x); #{body}; end\n def helper(a); #{callee}; end\nend")
      methods = {"run"=>["/runbox/app"+file,2,"run"],"helper"=>["/runbox/app"+file,3,"helper"]}
      info = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      scan = Chain::OrderedSlice::Returns.new({"modules"=>{"Shop"=>info},"constants"=>["Shop"]},late)
      scan.index(root,nil)
      g = Chain::Graph.new
      [OUT,ARG].each { |id| g.add(id,:outside,stop: :local_binding) }
      model = Chain::ProductBaseline.new([g,[OUT,ARG],[],[],[]],
        {OUT=>[:untyped,nil],ARG=>input ? [:typed,input] : [:untyped,nil]})
      scan.apply(model).replay([])[OUT]
    end
  end

  def test_transfer
    assert_equal Set["::String"],trial("@v=x; @v",input:"::String").types
    assert_equal Set["::Integer"],trial("helper(y=1); y").types
    assert_nil trial("@v=x; helper(1); @v",input:"::String")
    assert_nil trial("@v=1 if x; @v")
  end
end
