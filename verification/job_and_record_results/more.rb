# More ways to change what a save, a destroy, a touch, and a queued job end in, at 314df155a. Uses H and MK of genr.rb.
require "fileutils"; FileUtils.mkdir_p("n2")
H = "class Rec < ApplicationRecord\n  self.table_name = \"coupons\"\n  self.inheritance_column = nil\n%s\nend\n"
MK = "Rec.insert_all([{ id: 900, code: \"a\", percent: 1 }]) unless Rec.exists?(900)\n    "
D = "Rec.find(900).destroy"; S = "Rec.find(900).save"; T = "Rec.find(900).touch(:expires_on)"
F = {
  "x0_control" => ["", S, "true"],
  "x1_define" => ["  %w[destroy].each { |k| define_method(\"_run_\#{k}_callbacks\") { |*, &b| b.call; :odd } }", D, ":odd"],
  "x2_connection" => ["  def self.with_connection(**) = (super; :odd)", D, ":odd"],
  "x3_connection_concern" => ["  extend RecOdd", S, ":odd", "module RecOdd\n  def with_connection(**) = (super; :odd)\nend\n"],
  "x4_run_concern" => ["  include RecOdd", S, ":odd", "module RecOdd\n  def run_callbacks(kind, *) = (super; :odd)\nend\n"],
  "x5_run_base" => ["", D, ":odd", "module RecOdd\n  def run_callbacks(kind, *) = (super; :odd)\nend\nActiveRecord::Base.include(RecOdd)\n", :i],
  "x6_redefine" => ["  define_callbacks :save\n  def _run_save_callbacks = :odd", S, ":odd"],
  "x7_update_record" => ["  def _update_record(*) = (super; :odd)", S, "true"],
  "x8_create_or_update" => ["  def create_or_update(**) = (super; :odd)", S, ":odd"],
  "x9_or_update_concern" => ["  include RecOdd", S, ":odd", "module RecOdd\n  private def create_or_update(...) = (super; :odd)\nend\n"],
  "y1_around_halt" => ["  around_save { |r, b| :odd }", S, "nil"],
  "y2_around_destroy_halt" => ["  around_destroy { |r, b| :odd }", D, "nil"],
  "y3_abort" => ["  before_destroy { throw :abort }", D, "false"],
  "y4_touch_new" => ["", "Rec.new.touch rescue :raised", ":raised"],
  "y5_alias" => ["  def odd_freeze = (super_freeze; :odd)\n  alias super_freeze freeze\n  alias freeze odd_freeze", D, ":odd"],
  "y6_delegate" => ["  attr_reader :box\n  delegate :freeze, to: :itself_too\n  def itself_too = [1]", D, "[1]"],
  "y7_valid" => ["  def valid?(*) = :odd", S, "true"],
  "y8_perform_validations" => ["  def perform_validations(*) = nil", S, "nil"],
  "y9_update" => ["  def save(**) = (super; :odd)", "Rec.find(900).update(percent: 3)", ":odd"],
  "z1_toggle" => ["  def update_attribute(*) = :odd", "Rec.find(900).toggle!(:percent)", ":odd"],
  "z2_update_columns" => ["  def update_columns(*) = :odd", "Rec.find(900).update_column(:percent, 4)", ":odd"],
  "z3_freeze_late" => ["", "Rec.class_eval { def freeze = :odd }\n    #{D}", ":odd"],
  "z4_freeze_one" => ["", "r = Rec.find(900)\n    def r.freeze = :odd\n    r.destroy", ":odd"],
  "z5_connection_late" => ["", "Rec.define_singleton_method(:with_connection) { |**o, &b| super(**o, &b); :odd }\n    #{D}", ":odd"],
  "z6_missing" => ["  undef_method :freeze\n  def method_missing(n, *) = n == :freeze ? :odd : super\n  def respond_to_missing?(n, a = false) = n == :freeze || super", D, ":odd"],
  "z7_uninstall" => ["  class << self\n    undef_method :with_connection\n    def method_missing(n, *) = n.start_with?(\"with_c\") ? :odd : super\n  end", D, ":odd"],
}
F.each do |name, (body, call, value, extra, i)|
  files = { "app/models/rec.rb" => format(H.sub("%s") { "%s" }, body), "app/models/job_probe.rb" => "class JobProbe\n  def self.p1\n    #{MK}#{call}\n  end\nend\n" }
  files[i ? "config/initializers/rec_odd.rb" : "app/models/concerns/rec_odd.rb"] = i ? "ActiveSupport.on_load(:active_record) do\n#{extra.gsub(/^(?=.)/, "  ").sub("ActiveRecord::Base.include", "include")}end\n" : extra if extra
  File.write("n2/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{files.inspect} }.freeze\nCASES = [[#{name.inspect}, nil, #{value.inspect}, \"JobProbe.p1\"]].freeze\n")
end
O = "class OtherJob < ActiveJob::Base\n  def perform(*) = nil\nend\n"; J = "class J1Job < ActiveJob::Base\n%s  def perform(*) = nil\nend\n"
{ "q1_basic_proxy" => ["class Wrap < BasicObject\n  def initialize(job) = @job = job\n  def method_missing(n, ...) = n == :enqueue ? :odd : @job.public_send(n, ...)\n  def respond_to_missing?(*) = true\nend\n", "J1Job.perform_later(Wrap.new(J1Job.new))"],
  "q2_kind_of" => ["class Wrap\n  alias is_a? equal?\n  def equal?(*) = true\n  define_method(:is_a?) { |_| true }\n  def enqueue(*) = OtherJob.new\nend\n", "J1Job.perform_later(Wrap.new)"],
  "q3_delegator" => ["class Wrap < SimpleDelegator\n  def enqueue(*) = :odd\n  delegate :is_a?, to: :__getobj__\nend\n", "J1Job.perform_later(Wrap.new(J1Job.new))"],
  "q4_low" => ["class Wrap < J1Job\n  def enqueue(*) = :odd\nend\n", "J1Job.perform_later(Wrap.new)"],
  "q5_halted" => ["class Wrap < J1Job\n  before_enqueue { throw :abort }\nend\n", "Wrap.perform_later(1)"],
  "q6_block" => ["class Wrap < J1Job\nend\n", "Wrap.perform_later(1) { |j| next :odd }"],
}.each { |name, (x, call)| File.write("n2/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{{ "app/jobs/other_job.rb" => O, "app/jobs/j1_job.rb" => format(J, ""), "app/jobs/wrap.rb" => x, "app/models/job_probe.rb" => "class JobProbe\n  def self.p1\n    #{call}\n  end\nend\n" }.inspect} }.freeze\nCASES = [[#{name.inspect}, nil, \":odd\", \"JobProbe.p1\"]].freeze\n") }
