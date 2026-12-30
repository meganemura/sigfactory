# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "checked_exits"

class CheckedExitsTest < Minitest::Test
  def check(arg: "::Integer",late: Set.new,nullable: false,override: false,tail: "")
    generated = "Shop::GeneratedAttributeMethods"
    modules = {
      "Shop"=>{"class"=>true,"objects"=>["Shop",generated],"methods"=>override ? {"stock"=>0} : {}},
      generated=>{"methods"=>{"stock"=>["generated",1,"stock"]}},
      "Integer"=>{"objects"=>["Integer","Numeric"],"methods"=>{">="=>0}}
    }
    pins = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))
    scan = Chain::CheckedExits.new({"modules"=>modules,"constants"=>["Shop"]},late,pins)
    path = "app/shop.rb"
    calls = [["stock",5,"::Integer"],[">=",10,"bool"]].map do |name,width,type|
      {"method_name"=>name,"kind"=>"typed","start"=>{"line"=>3,"column"=>0},
       "end"=>{"line"=>3,"column"=>width},"return_type"=>type,"receiver_type"=>"::Integer",
       "arguments"=>[{"type"=>arg}],"method_decls"=>["::Integer#>="]}
    end
    nodes = [[3,0,3,5,"send","::Integer"],[3,0,3,10,"send","bool"],[3,9,3,10,"int","::Integer"]]
    Dir.mktmpdir do |root|
      %w[app sig/sigfactory .sigfactory].each { |dir| FileUtils.mkdir_p(File.join(root,dir)) }
      File.write(File.join(root,path),"class Shop\ndef allowed?\nstock >= 1\n#{tail}\nend\nend")
      File.write(File.join(root,"sig/sigfactory/shop.rbs"),"class ::Shop\n def stock: () -> ::Integer\nend")
      col = {"name"=>"stock","reads"=>"::Integer","null"=>nullable}
      File.write(File.join(root,".sigfactory/facts.json"),JSON.generate(models: [{name:"Shop",attributes:[col]}]))
      scan.index(root,{path=>{"calls"=>calls}})
      row = [path,2,"::Shop",false,"allowed?","bool",[]]
      catch(:stop) { scan.verify(scan.defs.keys.fetch(0),row,{path=>nodes}) }
    end
  end

  def test_column_and_comparison
    assert_equal Set["bool"],check
    assert_equal :arguments,check(arg:"::String")
    assert_equal :dispatch,check(late:Set[["Integer",">="]])
    assert_equal :reader,check(override:true)
    assert_equal :column,check(nullable:true)
    assert_equal :join,check(tail:"nil")
  end

  def test_unknown_early_return
    row = ["app/shop.rb",2,"::Shop",false,"allowed?","bool",["untyped"]]
    assert_nil Chain::CheckedExits.answers([row]).values.first
  end
end
