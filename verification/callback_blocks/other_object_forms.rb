# frozen_string_literal: true

page = ->(body, more = {}, base: "ActionController::Base") { { "app/controllers/zpages_controller.rb" => "class ZpagesController < #{base}\n#{body}\n  def zval\n    run_callbacks(:process_action) { 1 }\n    @zdata\n  end\nend\n" }.merge(more) }
one = ->(name, body, more = {}, **o) { [name, page[body, more, **o], "ZpagesController"] }
fill = "  def initialize\n    @zdata = Customer.new\n    super\n  end\n"
late = "  before_action :zload\n  def show = @zone\n  def zload = @zone = Customer.new\n"
[
  one["a variable read before its callback", "#{fill}  before_action { @zdata = @zone }\n#{late}"],
  one["the same, in a def", "#{fill}  before_action :zcopy\n  def zcopy = @zdata = @zone\n#{late}"],
  one["a variable set by initialize", "  def initialize\n    @zone = 1\n    @zdata = 1\n    super\n  end\n  before_action { @zdata = @zone }"],
  one["a block that sets nil", "#{fill}  before_action { @zdata = nil }"],
  one["a block that removes", "  def initialize\n    @zdata = 1\n    super\n  end\n  before_action { remove_instance_variable(:@zdata) }"],
  one["a test's setup with a local of the class body", "", { "app/services/ztest.rb" => "require \"active_support/test_case\"\nclass Ztest < ActiveSupport::TestCase\n  def initialize(name = \"a\") = super\n  zstart = 1\n  setup { @zdata = zstart }\n  zstart = \"s\"\n  def zval\n    run_callbacks(:setup)\n    @zdata\n  end\nend\n" }].then { |n, f, _| [n, f, "Ztest"] },
  one["a mailer", "", { "app/mailers/zmailer.rb" => "class Zmailer < ActionMailer::Base\n  zstart = 1\n  before_action { @zdata = zstart }\n  before_action { @zmine = 1 }\n  zstart = \"s\"\n  def zval\n    run_callbacks(:process_action) { 1 }\n    @zdata\n  end\n  def zval2\n    run_callbacks(:process_action) { 1 }\n    @zmine\n  end\nend\n" }].then { |n, f, _| [n, f, "Zmailer"] },
  one["a job's rescue_from", "", { "app/jobs/zjob.rb" => "class Zjob < ActiveJob::Base\n  rescue_from(KeyError) { @zmine = 1 }\n  def zval\n    rescue_with_handler(KeyError.new(\"a\"))\n    @zmine\n  end\nend\n" }].then { |n, f, _| [n, f, "Zjob"] },
  one["a handler run on another object", "  rescue_from(KeyError) { @zdata = \"s\" }", { "app/services/zother.rb" => "class Zother\n  def initialize = @zdata = 1\n  def zval\n    ZpagesController.rescue_with_handler(KeyError.new(\"a\"), object: self)\n    @zdata\n  end\nend\n" }].then { |n, f, _| [n, f, "Zother"] },
]
