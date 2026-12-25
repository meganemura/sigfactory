# frozen_string_literal: true

# With check_tests on: a test hands the nil, and code of the app reads it by a way that the texts show in the test alone. Zseen reads the parameter of the module's or the class's method.
conf = "Sigfactory.infer_types = true\nSigfactory.check_tests = true\n"
job = "class Zjob\n  def zput(zu)\n    zfirst(zu)\n    zu.email\n  end\n\n  def zfirst(zu) = zu.email\nend\n"
mix = "module Zmix\n  def zfirst(zu) = $zseen = zu\nend\n"
qq = "class Qq\n  def zrun = Zjob.new.zput(Customer.first!)\nend\n"
t = ->(body, more = "") { "require \"test_helper\"\n\nclass ZjobTest < ActiveSupport::TestCase\n  setup { @zc = Customer.find_by(id: 0) }\n#{more}\n  test(\"puts\") do\n    #{body}\n  end\nend\n" }
f = ->(name, body, more = "", files = {}) { [name, { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "config/sigfactory.rb" => conf, "app/services/zjob.rb" => job, "app/services/zmix.rb" => mix, "app/services/qq.rb" => qq, "test/zjob_test.rb" => t[body, more] }.merge(files), "Qq"] }
[
  f["control", "Zjob.new.zput(@zc)", "", { "app/services/zmix.rb" => "class Zmix\nend\n" }],
  f["a stub", "job = Zjob.new\n    job.stub(:zfirst, ->(zu) { $zseen = zu }) { job.zput(@zc) rescue nil }", "", { "app/services/zmix.rb" => "class Zmix\nend\n" }],
  f["define_singleton_method", "job = Zjob.new\n    job.define_singleton_method(:zfirst) { |zu| $zseen = zu }\n    job.zput(@zc)", "", { "app/services/zmix.rb" => "class Zmix\nend\n" }],
  f["a def in the test", "job = Zjob.new\n    def job.zfirst(zu) = $zseen = zu\n    job.zput(@zc)", "", { "app/services/zmix.rb" => "class Zmix\nend\n" }],
  f["a mock", "job = Zjob.new\n    job.define_singleton_method(:zfirst, &->(zu) { $zseen = zu })\n    job.zput(@zc)", "", { "app/services/zmix.rb" => "class Zmix\nend\n" }],
]
