# [name, source, run-time expression]: the type written for Q#get must hold the value.
# A def that ends with an if or case where an arm raises: with
# SIGFACTORY_BRANCH_ENDS=1 the arm that reached only Kernel#raise or fail
# gives no value, and the other arms' join is the result. Run them also with
# that switch. A raise of the app's own, or one a module or a computed
# define_method puts ahead of Kernel's, gives a value.
CASES = [
  ["BE1 raise arm, missing else", "class Q\n  def get(n = 1)\n    if n == 0\n      1\n    elsif n < 0\n      raise ArgumentError\n    end\n  end\nend\n", "Q.new.get"],
  ["BE2 raise arm, else", "class Q\n  def get(n = 0)\n    if n == 0\n      1\n    else\n      fail \"no\"\n    end\n  end\nend\n", "Q.new.get"],
  ["BE3 case with a raising else", "class Q\n  def get(n = 2)\n    case n\n    when 1 then :one\n    when 2 then \"two\"\n    else raise ArgumentError\n    end\n  end\nend\n", "Q.new.get"],
  ["BE4 own raise", "class Q\n  def raise(*) = \"kept\"\n\n  def get(n = 1)\n    if n == 0\n      1\n    else\n      raise ArgumentError\n    end\n  end\nend\n", "Q.new.get"],
  ["BE5 prepended raise", "module Soft\n  def raise(*) = :kept\nend\n\nclass Q\n  prepend Soft\n\n  def get(n = 1)\n    if n == 0\n      1\n    else\n      raise ArgumentError\n    end\n  end\nend\n", "Q.new.get"],
  ["BE6 computed define_method raise", "class Q\n  def get(n = 1)\n    if n == 0\n      1\n    else\n      raise ArgumentError\n    end\n  end\nend\nQ.send(:define_method, [\"rai\", \"se\"].join) { |*| :kept }\n", "Q.new.get"],
  ["BE7 rescued raise", "class Q\n  def get(n = 1)\n    if n == 0\n      1\n    else\n      raise ArgumentError\n    end\n  rescue ArgumentError\n    \"rescued\"\n  end\nend\n", "Q.new.get"],
  ["BE8 included raise", "module Soft\n  def raise(*) = :kept\nend\n\nclass Q\n  include Soft\n\n  def get(n = 1)\n    if n == 0\n      1\n    else\n      raise ArgumentError\n    end\n  end\nend\n", "Q.new.get"]
]
