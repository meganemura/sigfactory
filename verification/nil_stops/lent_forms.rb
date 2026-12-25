# frozen_string_literal: true

# With check_tests on: a test hands a value that may be nil. The first is the case LentNils is for; each of the others has a refusal that is no lent nil and must stay.
conf = "Sigfactory.infer_types = true\nSigfactory.check_tests = true\n"
job = "class Zjob\n  def zput(zu) = zu.email\nend\n"
qq = "class Qq\n  def zrun = Zjob.new.zput(Customer.first!)\nend\n"
t = ->(on) { "require \"test_helper\"\n\nclass ZjobTest < ActiveSupport::TestCase\n  setup { @zc = Customer.first }\n\n  test(\"puts\") { #{on} }\nend\n" }
base = { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "config/sigfactory.rb" => conf, "app/services/zjob.rb" => job, "app/services/qq.rb" => qq }
hand = { "app/services/zold.rb" => "class Zold\n  def zput(zu) = zu.nil? ? \"none\" : zu.email\nend\n", "sig/zold.rbs" => "class Zold\n  def zput: (::Customer zu) -> ::String?\nend\n" }
f = ->(name, on, more = {}) { [name, base.merge(more, "test/zjob_test.rb" => t[on]), "Qq"] }
[
  f["right", "Zjob.new.zput(@zc)"],
  f["a signature by hand", "Zold.new.zput(@zc)", hand],
  f["both on one line", "Zjob.new.zput(@zc); Zold.new.zput(@zc)", hand],
  f["a chain of one name", "Zfirst.new.zput(1).zput(@zc)", hand.merge("app/services/zfirst.rb" => "class Zfirst\n  def zput(zn) = Zold.new\nend\n", "sig/zfirst.rbs" => "class Zfirst\n  def zput: (::Integer zn) -> ::Zold\nend\n")],
  f["one in the argument of the other", "Zold.new.zput(@zc.tap { Zjob.new.zput(@zc) })", hand],
  f["a chain, ours then by hand", "Zjob.new.zown.zput(@zc)", hand.merge("app/services/zjob.rb" => "class Zjob\n  def zown = Zold.new\n  def zput(zu) = zu.email\nend\n")],
  f["a union of both", "(Customer.count > 0 ? Zjob.new : Zold.new).zput(@zc)", hand],
  f["a class below with a line by hand", "Zlow.new.zput(@zc)", { "app/services/zlow.rb" => "class Zlow < Zjob\n  def zput(zu) = zu.nil? ? \"none\" : zu.email\nend\n", "sig/zlow.rbs" => "class Zlow < ::Zjob\n  def zput: (::Customer zu) -> ::String?\nend\n" }],
  f["a class below with nothing of its own", "Zlow.new.zput(@zc)", { "app/services/zlow.rb" => "class Zlow < Zjob\nend\n" }],
  f["the other parameter by hand", "Zold.new.zput(@zc, zu: @zc)", hand.merge("app/services/zold.rb" => "class Zold\n  def zput(zu, zv: nil) = zu.nil? ? \"none\" : zu.email\nend\n", "sig/zold.rbs" => "class Zold\n  def zput: (::Customer zu, ?zu: ::Customer) -> ::String?\nend\n")],
  f["a line by hand for the class itself", "Zjob.new.zput(@zc); Zjob.zput(@zc)", { "app/services/zjob.rb" => "class Zjob\n  def self.zput(zu) = zu.nil? ? \"none\" : zu.email\n  def zput(zu) = zu.email\nend\n", "sig/zjob.rbs" => "class Zjob\n  def self.zput: (::Customer zu) -> ::String?\nend\n" }],
  f["a parameter of its own that is typed by a call of the app", "Zjob.new.zput(@zc, 1); Zjob.new.zgive(@zc)", { "app/services/zjob.rb" => "class Zjob\n  def zput(zu, zn = 1) = zu.email\n  def zgive(zu) = zu.nil? ? \"none\" : zu.email\nend\n", "app/services/qq.rb" => "class Qq\n  def zrun = Zjob.new.zput(Customer.first!)\n  def ztwo = Zjob.new.zgive(Customer.first!)\nend\n" }]
]
