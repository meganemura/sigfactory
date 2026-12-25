# frozen_string_literal: true

# With check_tests on: a test hands a value that may be nil. `right` is the case LentNils is for; the others say a line that is no lent nil.
conf = "Sigfactory.infer_types = true\nSigfactory.check_tests = true\n"
job = "class Zjob\n  def zput(zu) = zu.email\nend\n"
call = "class Zcaller\n  def go = Zjob.new.zput(Customer.first!)\nend\n"
qq = "class Qq\n  def zrun = Zjob.new.zput(Customer.first!)\nend\n"
t = ->(on, more = "") { "require \"test_helper\"\n\nclass ZjobTest < ActiveSupport::TestCase\n  setup { @zc = Customer.first }\n#{more}\n  test(\"puts\") { #{on} }\nend\n" }
base = { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "config/sigfactory.rb" => conf, "app/services/zjob.rb" => job, "app/services/zcaller.rb" => call, "app/services/qq.rb" => qq }
hand = { "app/services/zold.rb" => "class Zold\n  def zput(zu) = zu.nil? ? \"none\" : zu.email\nend\n", "sig/zold.rbs" => "class Zold\n  def zput: (::Customer zu) -> ::String?\nend\n" }
[
  ["right", base.merge("test/zjob_test.rb" => t["Zjob.new.zput(@zc)"]), "Qq"],
  ["a method with a signature by hand, alone", base.merge(hand, "test/zjob_test.rb" => t["Zold.new.zput(@zc)"]), "Qq"],
  ["a method with a signature by hand, beside the other", base.merge(hand, "test/zjob_test.rb" => t["Zjob.new.zput(@zc); Zold.new.zput(@zc)"]), "Qq"],
  ["a library's new", base.merge("app/services/zjob.rb" => "class Zjob\n  def initialize(zs) = @zs = zs.upcase\n  def zput(zu) = zu.email\nend\n", "app/services/zcaller.rb" => "class Zcaller\n  def go = Zjob.new(\"a\").zput(Customer.first!)\nend\n", "app/services/qq.rb" => "class Qq\n  def zrun = Zjob.new(\"a\").zput(Customer.first!)\nend\n", "test/zjob_test.rb" => t["Pathname.new(@zc&.email)"]), "Qq"]
]
