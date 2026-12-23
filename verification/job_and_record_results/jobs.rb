require "fileutils"
load "#{ENV.fetch("SIGFACTORY")}/test/probes/perform-later/later_new_shop_cases.rb"
O = "Instance[#{OTHER_JOB.inspect}]"
J = "class J1Job < ActiveJob::Base\n%s  def perform(*) = nil\nend\n"
M = "module FakeNew\n  def new(*) = OtherJob.new\nend\n"
MO = "module FakeNew\n  def enqueue(*) = :odd\nend\n"
run = ->(before) { "class JobProbe\n  def self.p1\n#{before.gsub(/^/, "    ")}\n    J1Job.perform_later(1)\n  end\nend\n" }
plain = run["1"]
new = {
  "string" => { p: run["J1Job.class_eval \"def self.new(*) = OtherJob.new\""] },
  "instance_eval" => { p: run["J1Job.instance_eval { def new(*) = OtherJob.new }"] },
  "extend_in_def" => { m: M, p: run["J1Job.extend(FakeNew)"] },
  "singleton_prepend" => { m: M, p: run["J1Job.singleton_class.prepend(FakeNew)"] },
  "alias" => { j: "  class << self\n    def make(*) = OtherJob.new\n    alias new make\n  end\n", p: plain },
  "alias_method" => { j: "  def self.make(*) = OtherJob.new\n  singleton_class.alias_method(:new, :make)\n", p: plain },
  "alias_later" => { j: "  def self.make(*) = OtherJob.new\n", p: run["J1Job.singleton_class.send(:alias_method, :new, :make)"] },
  "delegate" => { j: "  class << self\n    delegate :new, to: :other\n    def other = OtherJob\n  end\n", p: plain },
  "def_delegator" => { j: "  class << self\n    extend Forwardable\n    def_delegators :other, :new\n    def other = OtherJob\n  end\n", p: plain },
  "concern" => { m: "module FakeNew\n  extend ActiveSupport::Concern\n  class_methods do\n    def new(*) = OtherJob.new\n  end\nend\n", j: "  include FakeNew\n", p: plain },
  "inherited" => { m: M, j: "  def self.inherited(k) = (super; k.extend(FakeNew))\n", x: "class J3Job < J1Job\nend\n", p: run["1"].sub("J1Job.perform", "J3Job.perform") },
  "class_class" => { x: "class Class\n  def make(*) = OtherJob.allocate\nend\n", p: run["Class.define_method(:new) { |*a| self == J1Job ? OtherJob.allocate.tap { |j| j.send(:initialize) } : allocate.tap { |j| j.send(:initialize, *a) } }"] },
  "computed" => { p: run["J1Job.define_singleton_method(\"n\#{\"e\"}w\") { |*| OtherJob.new }"] },
  "refine" => { x: "module RefNew\n  refine J1Job.singleton_class do\n    def new(*) = OtherJob.new\n  end\nend\n", p: "using RefNew\n" + plain },
  "initializer" => { i: "Rails.application.config.to_prepare { J1Job.define_singleton_method(:new) { |*| OtherJob.new } }\n", p: plain },
  "job_or" => { j: "  def self.job_or_instantiate(*) = OtherJob.new\n", p: plain },
  "an_is_a" => { x: "class Pretend\n  def is_a?(_) = true\n  def enqueue(*) = OtherJob.new\nend\n", p: plain.sub("(1)", "(Pretend.new)") },
}
enq = {
  "enqueue_own" => { j: "  def enqueue(*) = :odd\n", p: plain },
  "enqueue_mixed" => { m: MO, j: "  include FakeNew\n", p: plain },
  "enqueue_prepend_def" => { m: MO, p: run["J1Job.prepend(FakeNew)"] },
  "enqueue_one" => { p: "class JobProbe\n  def self.p1\n    job = J1Job.new\n    def job.enqueue(*) = :odd\n    J1Job.perform_later(job)\n  end\nend\n" },
  "enqueue_define" => { p: run["J1Job.define_method(:enqueue) { |*| :odd }"] },
  "enqueue_base" => { i: "ActiveSupport.on_load(:active_job) { prepend(Module.new { def enqueue(*) = :odd }) }\n", p: plain },
  "enqueue_attr" => { j: "  attr_accessor :enqueue\n  def initialize(*) = (super; @enqueue = :odd)\n", p: plain },
  "later_own" => { j: "  def self.perform_later(*) = (super; :odd)\n", p: plain },
  "later_base" => { i: "ActiveSupport.on_load(:active_job) { singleton_class.prepend(Module.new { def perform_later(*) = :odd }) }\n", p: plain },
  "later_set" => { j: "  def self.set(*) = JobSetter.new\n", x: "class JobSetter\n  def perform_later(*) = :odd\nend\n", p: plain.sub("J1Job.perform", "J1Job.set(wait: 1).perform") },
  "configured_prepend" => { i: "Rails.application.config.to_prepare { ActiveJob::ConfiguredJob.prepend(Module.new { def perform_later(*) = :odd }) }\n", p: plain.sub("J1Job.perform", "J1Job.set(wait: 1).perform") },
}
FileUtils.mkdir_p("job")
{ O => new, ":odd" => enq }.each do |value, forms|
  forms.each do |name, f|
    files = { "app/jobs/other_job.rb" => "class OtherJob < ActiveJob::Base\n  def perform(*) = nil\nend\n", "app/jobs/j1_job.rb" => format(J, f[:j]), "app/models/job_probe.rb" => f[:p] }
    files["app/jobs/fake_new.rb"] = f[:m] if f[:m]
    files["config/initializers/zz_job.rb"] = f[:i] if f[:i]
    if f[:x]
      const = f[:x][/(?:class|module) (\w+)/, 1]
      if const == "Class" then files["config/initializers/zz_class.rb"] = f[:x]
      else files["app/jobs/#{const.gsub(/(?<=[a-z0-9])(?=[A-Z])/, "_").downcase}.rb"] = f[:x] end
    end
    File.write("job/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{files.inspect} }.freeze\nCASES = [[#{name.inspect}, nil, #{value.start_with?("Inst") ? value.inspect : value.inspect}, \"JobProbe.p1\"]].freeze\n")
  end
end
