# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "verified_forms"

class ExitFormsTest < Minitest::Test
  def edit(text,mode=:explicit)
    body = Prism.parse(text).value.statements.body.first
    edits = Chain::ExitForms.new.plan(body,mode)
    result = Chain::ExitForms.edit(text,edits)
    refute_nil result
    assert_equal text.count("\n"),result.count("\n")
    result
  end

  def covered?(text)
    Chain::VerifiedForms.complete?(Prism.parse(text).value.statements.body.first.body)
  end

  def test_branch_coverage
    source = "def price(x)\n if x\n '品'\n end\nend"
    refute covered?(source)
    explicit = edit(source)
    assert covered?(explicit)
    assert_includes explicit,"return nil"
    assert_includes explicit,"return ('品')"
    assert covered?(edit("def cost; case mode; when 1; 2; else; 3; end; end"))
    assert covered?(edit("def cost; value if ready; end"))
  end

  def test_handlers
    text = "def cost; a; rescue Error; b; rescue; c; else; d; ensure; close; end"
    explicit = edit(text)
    assert covered?(explicit)
    assert_equal 3,explicit.scan("return (").size
    assert_includes explicit,"ensure; close"
    refute covered?("def price; return a; rescue; b; end")
  end

  def test_guard
    text = "def cost; return 1 unless ready; 2; end"
    assert_includes edit(text,:joined),"unless (ready); (1); else; (2); end"
    unsafe = "def cost; return x if x=read; 2; end"
    assert_equal unsafe,edit(unsafe,:joined)
    refute Chain::VerifiedForms.usable?(["::String","untyped"])
    refute Chain::VerifiedForms.usable?(["bot"])
  end

  def trial(handler:"raise",printed:["::String","bot"],late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      path = "app/shop.rb"
      source = "class Shop\n def cost; @cost ||= compute; rescue; #{handler}; end\nend"
      File.write(File.join(root,path),source)
      body = Prism.parse(source).value.statements.body.first.body.body.first
      text = Chain::ExitForms.edit(source,Chain::ExitForms.new.plan(body,:explicit))
      info = {"class"=>true,"objects"=>["Shop","Kernel"],"methods"=>{"cost"=>["/runbox/app/#{path}",2,"cost"]}}
      table = {"modules"=>{"Shop"=>info,"Kernel"=>{"methods"=>{"raise"=>0}}},"constants"=>["Shop"]}
      scan = Chain::VerifiedForms.new(table,late).index(root,nil)
      row = [path,2,"::Shop",false,"cost","untyped",[],false]
      scan.compare([row],[row.dup.tap { |r| r[6]=printed }],[row],{"explicit"=>{path=>text}})
      out,slot = "m:::Shop#cost","v:::Shop@cost"
      graph = Chain::Graph.new
      [out,slot].each { |id| graph.add(id,:outside,stop: :unknown) }
      model = Chain::ProductBaseline.new([graph,[out,slot],[],[],[]],{out=>[:untyped,nil],slot=>[:untyped,nil]})
      m = scan.apply(model)
      assert_empty m.replay([])
      m.replay([slot])[out]
    end
  end

  def test_field_contract_and_exception
    proof = trial
    assert_equal Set[[:decision,"v:::Shop@cost"]],proof.types
    assert_includes proof.assumptions,:nonreturning_kernel_raise
    assert_nil trial(printed:["::String"])
    assert_nil trial(late:Set[["Shop","raise"]])
    assert_nil trial(handler:"other")
  end
end
