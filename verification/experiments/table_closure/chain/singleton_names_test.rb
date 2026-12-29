# frozen_string_literal: true

require "minitest/autorun"
require_relative "singleton_names"

class SingletonNamesTest < Minitest::Test
  def test_one_visible_name_does_not_prove_dispatch
    classes = %w[Shop Local::Shop]
    index = classes.to_h { |name| [name,{"objects"=>[name],"methods"=>{}}] }
    assert_equal :unused,Chain::SingletonNames.match(index,classes,[])
    assert_equal :gap,Chain::SingletonNames.match(index,classes,[:sell])
    index["Shop"]["methods"]["sell"] = ["shop.rb",2,"sell"]
    assert_equal :narrowed,Chain::SingletonNames.match(index,classes,[:sell])
    index["Local::Shop"]["methods"]["sell"] = ["local.rb",3,"sell"]
    assert_equal :ambiguous,Chain::SingletonNames.match(index,classes,[:sell])
  end
end
