# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/performed"

# What a text may do after the boot to a job, a mailer, a model, or the parts
# of Rails between them, which the booted app does not show. No boot here:
# performed_test.rb has the types that a booted app gives, and
# test/probes/job-arguments the values.
class PerformedLateTest < Minitest::Test
  P = Sigfactory::Parameters
  SENDER = "class Sender\n  def go(any)\n    PackJob.perform_later(1)\n    PackMailer.packed(1).deliver_later\n    CrateJob.perform_later(Crate.first!)\n    %s\n  end\nend\n"
  TYPED = { "PackJob" => "::Integer", "PackMailer" => "::Integer", "CrateJob" => "::Crate" }.freeze

  # [the line in a method of the app, what keeps its type]
  LATE = [
    ["ActiveJob::Base.prepend(Wide)", []],
    ["ActiveJob::Arguments.singleton_class.prepend(Wide)", []],
    ["def (ActiveJob::Arguments).deserialize(all) = all", []],
    ["base = ActiveJob::Base", []],
    ["GlobalID::Locator.use(\"shop\") { |_| any }", []],
    ["ActionMailer::Base.prepend(Wide)", []],
    ["PackMailer.delivery_job = WideJob", []],
    ["ActiveSupport.on_load(:active_job) { prepend Wide }", []],
    ["any.extend(Between)", []],
    ["any.define_singleton_method(:arguments) { [\"wide\"] }", []],
    ["any.instance_values", []],
    ["any.fold([1], :perform)", ["PackMailer"]],
    [":perform.to_proc", ["PackMailer"]],
    ["any.each_of(:perform, 1)", ["PackMailer"]],
    ["PackMailer.prepend(Wide)", %w[CrateJob PackJob]],
    ["Crate.define_singleton_method(:find) { |*| any }", %w[PackJob PackMailer]],
    ["Crate.singleton_class.prepend(Wide)", %w[PackJob PackMailer]],
    ["PackMailer.singleton_class.define_method(:packed) { |*| any }", %w[CrateJob PackJob]],
    ["ActiveRecord::Relation.prepend(Wide)", %w[PackJob PackMailer]],
    ["def (ActiveRecord::Core::ClassMethods).find(*) = any", %w[PackJob PackMailer]],
    ["def any.find(*) = 1", []],
    ["Class.new(PackMailer) { def packed(size) = super(\"wide\") }.packed(1).deliver_now", %w[CrateJob PackJob]],
    ["Class.new(any) { def packed(size) = super(\"wide\") }", []],
    ["Class.new(PackMailer) { include(Unknown) }.packed(1).deliver_now", %w[CrateJob PackJob]],
    ["Crate.define_singleton_method(:name) { \"Tag\" }", %w[PackJob PackMailer]],
    ["Crate.define_method(:class) { Tag }", %w[PackJob PackMailer]],
    ["Crate.define_singleton_method(:instantiate_instance_of) { |*| any }", %w[PackJob PackMailer]],
    ["Crate.define_singleton_method(:relation) { any }", %w[PackJob PackMailer]],
    ["Crate.singleton_class.remove_method(:find)", %w[PackJob PackMailer]],
    ["Crate.singleton_class.class_eval { def find(*) = 1 }", []],
    ["any = Crate.singleton_class", %w[PackJob PackMailer]],
    ["Parcel.configure { |config| config.include Unknown }", []],
    ["PackMailer.define_singleton_method(:weigh) { 1 }", %w[CrateJob PackJob]],
    ["ActiveSupport.on_load(:parcel) { include any }", []],
    ["ActiveSupport.on_load(:action_controller) { any.include(any) }", []],
    ["any.with(arguments: [\"wide\"]) { |job| job.perform_now }", []],
    ["any.with(**any)", []],
    ["any.prepend(*[Wide])", []],
    ["any.prepend(Module.new { def deserialize_arguments(_) = 1 })", []],
    ["any.extend(Unknown)", []],
    ["any.extend(Module.new { include Unknown })", []],
    ["Class.new { any.instance_eval { extend Unknown } }", []],
    ["any.extend(Outer)", []],
    ["any.class_eval { def deserialize_arguments(_) = 1 }", []],
    ["any.class_eval(&any)", []],
    ["any.class_eval(\"def new = 1\")", []],
    ["any.define_method(any) { 1 }", []],
    ["any.send(:define_method, any) { 1 }", []],
    ["any.send(:remove_method, :deserialize)", []],
    ["class << any\n      def find(*) = 1\n    end", []],
    ["class << any\n      def go = @arguments = [\"wide\"]\n    end\n    any.perform_now", []],
    ["class << any\n      def go = arguments.replace([\"wide\"])\n    end\n    any.perform_now", []],
    ["class << any\n      def go = perform_later(\"wide\")\n    end\n    any.go", []],
    ["def any.go = new(\"wide\").enqueue\n    any.go", []],
    ["def any.go = @arguments = [\"wide\"]\n    any.perform_now", []],
    ["class << any\n      def go(name) = public_send(name, \"wide\")\n    end\n    any.go(:perform_later)", []],
    ["class << any\n      def go(name) = send(\"perform_\#{name}\", \"wide\")\n    end\n    any.go(:later)", []],
    ["class << any\n      def go(*all) = __send__(*all)\n    end\n    any.go(:perform_later, \"wide\")", []],
    ["class << any\n      def go(name) = method(name).call(\"wide\")\n    end\n    any.go(:perform_later)", []],
    ["class << any\n      def go(name) = public_send(:send, name, \"wide\")\n    end\n    any.go(:perform_later)", []],
    ["def any.go(name) = public_send(name, \"wide\")\n    any.go(:perform_later)", []],
    ["def any.go = arguments.replace([\"wide\"])\n    any.perform_now", []],
    ["class << any\n      include Unknown\n    end", []],
    ["class << any\n      def weigh = 1\n      alias find weigh\n    end", []],
    ["Object.const_set(:PackJob, any)", []],
    ["def Crate.find(*) = any", %w[PackJob PackMailer]],
    ["ApplicationRecord.extend(Wide)", %w[PackJob PackMailer]],
    ["Crate.public_send(:extend, Wide)", %w[PackJob PackMailer]]
  ].freeze

  def test_a_change_after_the_boot_takes_the_types_it_reaches
    LATE.each do |line, kept|
      assert_equal TYPED.slice(*kept), types({ "app/models/sender.rb" => format(SENDER, line) }).compact, line
    end
  end

  # What an app says of these classes without a change of them.
  PLAIN = [
    "ActionMailer::Base.deliveries.clear",
    "ActiveJob::Base.queue_adapter = :test",
    "ActionMailer::Base.delivery_method ||= :smtp",
    "ActiveJob.perform_all_later([])",
    "GlobalID::Locator.locate(any, only: Crate)",
    "rescue ActiveJob::DeserializationError",
    "any.is_a?(ActiveJob::Base)",
    "Crate.where(id: 1).find_each { |crate| crate.save }",
    "any.extend(Wide)",
    "Crate.public_send(:recent)",
    "any.tagged(perform: 1)",
    "any.with(size: 1)",
    "any.define_singleton_method(:weigh) { 1 }",
    "any.instance_exec(1) { |one| weigh(one) }",
    "any.prepend(\"wide\")",
    "class << any\n      def weigh = 1\n    end",
    "class << any\n      def weigh = public_send(:heavy, 1)\n    end",
    "def any.weigh = String.new(\"1\")",
    "Crate.define_singleton_method(:weigh) { 1 }",
    "Crate.singleton_class.remove_method(:weigh)",
    "ActiveRecord::Tasks::DatabaseTasks.singleton_class.prepend(Wide)",
    "ActiveSupport.on_load(:action_controller) { include any }",
    "Class.new.include(Unknown).new",
    "Class.new { include Unknown }.new",
    "Parcel.class_eval { def deserialize = 1 }",
    "PackMailer.with(arguments: 1).packed(1).deliver_later"
  ].freeze

  def test_a_plain_use_keeps_the_types
    PLAIN.each { |line| assert_equal TYPED, types({ "app/models/sender.rb" => format(SENDER, line) }), line }
  end

  # A group of RSpec is a class of its own, and an example an object of it.
  def test_what_a_group_of_rspec_includes
    sender = { "app/models/sender.rb" => format(SENDER, "") }
    groups = ["RSpec.configure { |config| config.include Unknown, type: :job }", "describe(Crate) { include Unknown }",
              "RSpec.describe(Crate) { context(1) { it { expect(any).to include(any) } } }", "feature(1) { scenario(1) { expect(any).to include(any) } }"]
    groups.each { |line| assert_equal TYPED, types(sender.merge("spec/crate_spec.rb" => "#{line}\n")), line }
    groups.each { |line| assert_empty types(sender.merge("lib/crate.rb" => "#{line}\n")).compact, line }
    ["Bus.configure { |config| config.include Unknown }", "any.describe { include Unknown }", "it { include Unknown }",
     "RSpec.configure { |config| any.include Unknown }", "describe(Crate) { any.include Unknown }", "describe(Crate) { any.on { include Unknown } }",
     "describe(Crate) { before { ActiveJob::Base.prepend Wide } }"].each do |line|
      assert_empty types(sender.merge("spec/crate_spec.rb" => "#{line}\n")).compact, line
    end
  end

  # The booted app shows what the boot did.
  def test_what_runs_at_the_boot_keeps_the_types
    ["ActiveJob::Base.prepend(Wide)", "Rails.application.config.to_prepare { ActionMailer::Base.include(Wide) }",
     "ActiveSupport.on_load(:active_job) { include Wide }"].each do |line|
      assert_equal TYPED, types({ "app/models/sender.rb" => format(SENDER, ""), "config/initializers/wide.rb" => "#{line}\n" }), line
    end
    later = "config/initializers/wide.rb"
    assert_empty types({ "app/models/sender.rb" => format(SENDER, ""), later => "Bus.subscribe(\"wide\") { ActiveJob::Base.prepend(Wide) }\n" }).compact
    own = "module ActiveJob\n  module Tracked\n    def track = 1\n  end\nend\n"
    assert_equal TYPED, types({ "app/models/sender.rb" => format(SENDER, ""), "vendor/tracked.rb" => own })
    assert_empty types({ "app/models/sender.rb" => format(SENDER, ""), "vendor/tracked.rb" => own.sub("Tracked", "Arguments") }).compact
  end

  def test_a_class_that_a_file_outside_the_boot_opens_again
    { "Crate" => %w[PackJob PackMailer], "PackJob" => %w[PackMailer CrateJob], "PackMailer" => %w[PackJob CrateJob] }.each do |name, kept|
      text = "class #{name}\n  def self.find(*) = 1\n  def process(*) = 1\nend\n"
      assert_equal TYPED.slice(*kept), types({ "app/models/sender.rb" => format(SENDER, ""), "lib/again.rb" => text }).compact, name
      assert_equal TYPED, types({ "app/models/sender.rb" => format(SENDER, ""), "lib/again.rb" => text.gsub(/find|process/, "weigh") }), name
    end
  end

  # Each block and file looks like one of the boot, and may run later.
  def test_what_only_looks_like_the_boot
    sender = { "app/models/sender.rb" => format(SENDER, "") }
    change = "ActiveJob::Base.prepend(Wide)"
    ["Parcel.configure { #{change} }", "Parcel.setup { #{change} }", "Parcel.to_prepare { #{change} }", "Parcel.all.each { #{change} }", "each { #{change} }",
     "ActiveSupport.on_load(:parcel) { #{change} }", "Rails.application.config.to_prepare { Parcel.configure { #{change} } }", "configure { #{change} }"].each do |line|
      assert_empty types(sender.merge("config/initializers/odd.rb" => "#{line}\n")).compact, line
    end
    boots = { "config/application.rb" => "require_relative \"../vendor/wide\"\nrequire \"far\"\n", "vendor/wide.rb" => "require_relative \"wide/more\"\n#{change}\n" }
    assert_equal TYPED, types(sender.merge(boots, "vendor/wide/more.rb" => change, "lib/far.rb" => change))
    late = "def later = require_relative(\"../vendor/wide\")\nParcel.setup { require \"far\" }\n"
    assert_empty types(sender.merge(boots, "config/application.rb" => late)).compact
    ["config/late/wide.rb", "lib/wide.rb", "app/views/crates/wide.html.erb.rb"].each { |path| assert_empty types(sender.merge(path => "#{change}\n")).compact, path }
    ["Rails.application.configure { #{change} }", "config.after_initialize { #{change} }", "[1].each { #{change} }", "Dir.glob(\"*\").each { #{change} }",
     "ActiveSupport::Reloader.to_prepare { #{change} }", "ActiveSupport.on_load(:parcel) { include Parcel }"].each do |line|
      assert_equal TYPED, types(sender.merge("config/initializers/odd.rb" => "#{line}\n")), line
    end
  end

  # The text of a module that a call makes is not read for its methods.
  def test_a_module_that_a_call_makes
    texts = { "app/models/sender.rb" => format(SENDER, "any.extend(Low)"), "app/models/low.rb" => "Low = Module.new do\n  def deserialize_arguments(_) = 1\nend\n" }
    assert_empty types(texts).compact
    assert_equal TYPED, types(texts.merge("app/models/low.rb" => "module Low\n  def weigh = 1\nend\n"))
  end

  # Later code changes a class through any constant that holds it.
  def test_a_class_that_the_boot_keeps_under_another_name
    sender = { "app/models/sender.rb" => format(SENDER, "HELD.define_singleton_method(:find) { |*| 1 }") }
    ["HELD = ActiveJob::Base", "HELD = [ActiveJob::Arguments]", "HELD = ActiveJob::Base.singleton_class", "Parcel.base = ActiveJob::Base", "ActiveJob::Base.tap { |base| HELD = base }",
     "ActiveSupport.on_load(:active_job) { HELD = self }", "ActiveSupport.on_load(:active_job) { |base| Parcel.base = base }", "module ActiveJob\n  class Base\n    HELD = self\n  end\nend",
     "include ActiveJob", "HELD = GlobalID::Locator", "HELD = Parcel.pick", "HELD, OTHER = Crate, 1"].each do |line|
      assert_empty types(sender.merge("config/initializers/odd.rb" => "#{line}\n")).compact, line
    end
    ["HELD = Crate", "OTHER = Crate\nHELD = OTHER", "HELD = ApplicationRecord.itself", "HELD = ActiveRecord::Base", "HELD ||= Crate"].each do |line|
      assert_equal TYPED.slice("PackJob", "PackMailer"), types(sender.merge("config/initializers/odd.rb" => "#{line}\n")).compact, line
    end
    ["HELD = Parcel", "OTHER = Crate", "HELD = Crate.new", "HELD = Struct.new(:size)"].each { |line| assert_equal TYPED, types(sender.merge("config/initializers/odd.rb" => "#{line}\n")), line }
  end

  # A file of the boot that code loads again runs after it.
  def test_a_file_of_the_boot_that_runs_again
    boot = { "config/initializers/odd.rb" => "ActiveJob::Base.prepend(Wide) if $late\n" }
    ["load Rails.root.join(\"config/initializers/odd.rb\").to_s", "load(\"\#{Rails.root}/config/initializers/odd.rb\")", "Kernel.load(any)", "send(:load, any)",
     "load File.join(\"config/initializers\", any)", "load \"config/\#{any}.rb\"", "Dir[\"config/initializers/*.rb\"].each { |file| load file }", "Rails.application.reloader.reload!", "ActiveSupport.run_load_hooks(:active_job, any)"].each do |line|
      assert_empty types(boot.merge("app/models/sender.rb" => format(SENDER, line))).compact, line
    end
    ["load Rails.root.join(\"db/seeds/crates.rb\")", "load File.expand_path(\"../../script/crates\", __dir__)", "any.load", "YAML.load(any)", "ActiveSupport.run_load_hooks(:parcel, any)"].each do |line|
      assert_equal TYPED, types(boot.merge("app/models/sender.rb" => format(SENDER, line))).compact, line
    end
  end

  # What Bundler writes into bin/ runs a file of a gem.
  def test_a_script_that_runs_a_gem
    texts = { "app/models/sender.rb" => format(SENDER, ""), "config/initializers/odd.rb" => "ActiveJob::Base.prepend(Wide) if $late\n" }
    script = "stub = File.expand_path(\"bundle\", __dir__)\nload(stub) if File.file?(stub)\nload Gem.bin_path(\"rake\", \"rake\")\n"
    assert_equal TYPED, types(texts.merge("bin/rake" => script)).compact
    ["stub = any\n", "stub.replace(any)\n", "other = stub\nother.replace(any)\n", "run { |stub| load(stub) }\n", "binding.local_variable_set(:stub, any)\n", "eval(any)\n", "stub += any\n",
     "load Gem.bin_path(any, any)\n", "def Gem.bin_path(*) = any\n", "Gem = any\n"].each do |line|
      assert_empty types(texts.merge("bin/rake" => script.sub("load(stub)", "#{line}load(stub)"))).compact, line
    end
  end

  # A setup of the app may name a method as Rails names one of a job.
  def test_the_object_of_the_app
    texts = { "app/models/sender.rb" => format(SENDER, "") }
    assert_equal TYPED, types(texts.merge("script/setup.rb" => "class << Rails.application\n  def name = \"Crates\"\nend\n")).compact
    ["def any = arguments.clear", "include Wide", "alias name to_s"].each do |line|
      refute_equal TYPED, types(texts.merge("script/setup.rb" => "class << Rails.application\n  #{line}\nend\n")).compact, line
    end
    refute_equal TYPED, types(texts.merge("script/setup.rb" => "class << any\n  def name = \"Crates\"\nend\n")).compact
  end

  def test_a_file_that_the_boot_itself_loads
    sender = { "app/models/sender.rb" => format(SENDER, ""), "config/initializers/odd.rb" => "ActiveJob::Base.include(Wide)\n" }
    load = "Dir[\"app/overrides/*.rb\"].each { load _1 }"
    assert_equal TYPED, types(sender.merge("config/application.rb" => "Rails.application.config.to_prepare do\n  #{load}\nend\n"))
    assert_empty types(sender.merge("config/application.rb" => "Bus.on do\n  #{load}\nend\n")).compact
  end

  # The table of a queue has a column of the name.
  def test_a_schema_that_names_a_column_arguments
    sender = { "app/models/sender.rb" => format(SENDER, "") }
    schema = "ActiveRecord::Schema[8.1].define(version: 1) do\n  create_table \"jobs\", force: :cascade do |t|\n    t.text \"arguments\"\n    t.index [\"arguments\"], name: \"by\"\n  end\n%send\n"
    assert_equal TYPED, types(sender.merge("db/queue_schema.rb" => schema.sub("%s", "")))
    ["  any.first.send(\"arguments\")\n", "  run(\"arguments\")\n", "  def weigh = 1\n"].each do |line|
      refute_equal TYPED, types(sender.merge("db/queue_schema.rb" => schema.sub("%s", line))), line
    end
    refute_equal TYPED, types(sender.merge("db/queue_schema.rb" => schema.sub("%s", "").sub("version: 1", "version: any.first.send('arguments')")))
    refute_equal TYPED, types(sender.merge("db/queue_schema.rb" => schema.sub("%s", "") + "ActiveJob::Base.prepend(Wide)\n"))
  end

  # A change counts whatever else its file says.
  def test_a_file_that_holds_the_change_alone
    sender = { "app/models/sender.rb" => format(SENDER, "any.extend(Low)") }
    assert_empty types(sender.merge("app/models/low.rb" => "module Low\n  def find(*) = 1\nend\n")).compact
    assert_empty types(sender.merge("app/models/low.rb" => "module Low\n  def weigh = 1\nend\n", "lib/odd.rb" => "any.undef_method(:find)\n")).compact
    assert_equal TYPED, types(sender.merge("app/models/low.rb" => "module Low\n  def weigh = 1\nend\n"))
  end

  # A bare call in what every class answers may run on the class of a job.
  def test_a_bare_call_in_what_every_class_answers_counts_for_every_job
    sender = { "app/models/sender.rb" => format(SENDER, "") }
    ["class Class\n  def widen = perform_later(\"wide\")\nend\n", "module Kernel\n  def widen = perform_later(\"wide\")\nend\n",
     "module Widens\n  def widen = perform_later(\"wide\")\nend\nModule.include(Widens)\n",
     "module Widens\n  def widen = perform_later(\"wide\")\nend\nclass Module\n  include Widens\nend\n",
     "module Widens\n  def widen = perform_later(\"wide\")\nend\nmodule Both\n  include Widens\nend\nObject.include(Both)\n"].each do |text|
      assert_equal TYPED.slice("PackMailer"), types(sender.merge("lib/widen.rb" => text), [bare("perform_later", "lib/widen.rb")]).compact, text
    end
    # A module of the same last name elsewhere is another one.
    twice = "module Widens\n  module ClassMethods\n    def widen = perform_later(\"wide\")\n  end\nend\nmodule Other\n  module ClassMethods\n  end\n\n  def self.included(base) = base.extend(ClassMethods)\nend\n"
    call = bare("perform_later", "lib/widen.rb").with(line: 3)
    assert_equal TYPED, types(sender.merge("lib/widen.rb" => twice), [call])
    assert_equal TYPED.slice("PackMailer"), types(sender.merge("lib/widen.rb" => twice.sub("extend(ClassMethods)", "extend(Widens::ClassMethods)")), [call]).compact
    above = twice.sub("module Other\n", "class Low < Widens\n  def self.widen(any) = any.extend(ClassMethods)\nend\nmodule ClassMethods\nend\nmodule Other\n")
    assert_equal TYPED.slice("PackMailer"), types(sender.merge("lib/widen.rb" => above), [call]).compact
    single = "module Widens\n  def widen = perform_later(\"wide\")\nend\nParcel.singleton_class.prepend(Widens)\n"
    assert_equal TYPED, types(sender.merge("lib/widen.rb" => single), [bare("perform_later", "lib/widen.rb")])
    assert_equal TYPED.slice("PackMailer"), types(sender.merge("lib/widen.rb" => single.sub("Parcel", "PackJob")), [bare("perform_later", "lib/widen.rb")]).compact
    plain = "module Widens\n  def widen = perform_later(\"wide\")\nend\n"
    ["Module.include(*[Widens])", "Module.include(any)", "Class.send(:include, Widens)", "Object.public_send(:include, *[Widens])", "class Module\n  include(*[Widens])\nend"].each do |line|
      assert_empty types(sender.merge("lib/widen.rb" => plain + line), [bare("perform_later", "lib/widen.rb")]).compact.except("PackMailer"), line
    end
    other = "class Parcel\n  def widen = perform_later(\"wide\")\nend\n"
    assert_equal TYPED, types(sender.merge("lib/widen.rb" => other), [bare("perform_later", "lib/widen.rb")])
  end

  def test_a_new_in_a_block_that_a_job_runs_counts_for_every_job
    text = "class Parcel\n  def widen = %s { new(\"wide\").enqueue }\nend\n"
    sender = { "app/models/sender.rb" => format(SENDER, "") }
    assert_equal TYPED.slice("PackMailer"), types(sender.merge("lib/widen.rb" => format(text, "PackJob.run")), [bare("new", "lib/widen.rb")]).compact
    assert_equal TYPED, types(sender.merge("lib/widen.rb" => format(text, "Parcel.run")), [bare("new", "lib/widen.rb")])
  end

  # A block that Rails runs around the job puts the record in the place of
  # its id, so perform gets the record from a call that passes the id.
  WRAP = <<~RUBY
    class PackJob < ApplicationJob
      around_perform do |job, block|
        size_or_id = job.arguments[0]
        size = size_or_id.is_a?(Integer) ? Crate.find(size_or_id) : size_or_id
        job.arguments[0] = size
        block.call
      end
    end
  RUBY

  def test_a_block_that_puts_the_record_in_the_place_of_its_id
    assert_equal "::Crate", wrapped.fetch("PackJob")
    assert_equal "::Crate | ::String", wrapped(more: [call("PackJob", "::String")]).fetch("PackJob")
    assert_equal "::Crate | nil", wrapped(more: [call("PackJob", "::Crate | nil")]).fetch("PackJob")
    assert_equal "::Crate | ::Crate & ::Crate::_Unsaved", wrapped(more: [call("PackJob", "::Crate & ::Crate::_Unsaved", "perform_now")]).fetch("PackJob")
    # A call of perform itself runs no block.
    direct = P::Call.new(path: "app/models/sender.rb", line: 6, name: "perform", kind: "typed", receiver: "lvar", receiver_type: "::PackJob", reached: ["::PackJob#perform"], arguments: [["x", "::Integer"]], keywords: {}, spread: nil)
    assert_equal "::Crate | ::Integer", wrapped(more: [direct]).fetch("PackJob")
  end

  def test_what_the_block_gives_is_not_known
    assert_nil wrapped(more: [call("PackJob", "untyped")]).fetch("PackJob")
    assert_nil wrapped(more: [call("PackJob", "::Numeric", "perform_now")]).fetch("PackJob")
    # The block writes the argument that the call left out.
    assert_nil wrapped(more: [call("PackJob", nil)]).fetch("PackJob")
    # So may a bare call where the text does not say what self is.
    bare = call("PackJob", nil).with(kind: "untyped", receiver: nil, receiver_type: nil, reached: [])
    assert_nil wrapped(more: [bare]).fetch("PackJob")
    assert_equal "::Crate", wrapped(more: [bare.with(name: "perform_now", receiver: "lvar", receiver_type: "untyped")]).fetch("PackJob")
    # The booted app runs no such block, or runs it on a condition.
    assert_nil wrapped(places: []).fetch("PackJob")
    assert_nil wrapped(places: ["app/jobs/pack_job.rb:3"]).fetch("PackJob")
  end

  # A class that nobody knows may be the job, and its id is found there too.
  def test_an_id_that_a_call_on_any_class_passes
    loose = call("PackJob", "::Integer").with(kind: "untyped", receiver: "lvar", receiver_type: "untyped", reached: [])
    assert_nil wrapped(line: "name.constantize.perform_later(1)", more: [loose], passes: "::String").fetch("PackJob")
  end

  # A test makes the job with nothing, and hands perform the record itself.
  def test_a_job_that_a_test_makes_and_performs
    made = call("PackJob", nil, "new")
    assert_equal "::Crate", wrapped(line: "PackJob.new.perform(Crate.first!)", more: [made]).fetch("PackJob")
    assert_nil wrapped(line: "PackJob.new.enqueue", more: [made]).fetch("PackJob")
  end

  def test_code_that_changes_what_the_block_does
    ["Crate.define_singleton_method(:find) { |*| any }", "PackJob.skip_callback(:perform, :around, any)", "PackJob.reset_callbacks(:perform)", "PackJob.__callbacks = any", "def any.is_a?(*) = true",
     "any.arguments[0] = 1", "any.arguments.clear", "Object.const_set(:Crate, any)"].each do |line|
      assert_nil wrapped(line: line).fetch("PackJob"), line
    end
    [WRAP.sub("Crate.find", "Parcel.find"), WRAP.sub("class PackJob < ApplicationJob\n", "class PackJob < ApplicationJob\n  Crate = Parcel\n"), WRAP.sub("job.arguments[0] = size\n", "job.arguments[0] = size; job.arguments.clear\n"),
     WRAP.sub("    block.call\n", "    block.call\n  end\n  before_perform do |job|\n    job.arguments[0] = 1\n")].each do |text|
      assert_nil wrapped(text: text).fetch("PackJob"), text
    end
  end

  def test_a_class_of_the_job_that_has_the_name
    assert_nil wrapped(selves: ["PackJob::Crate"]).fetch("PackJob")
    assert_nil wrapped(selves: ["PackJob::Integer"]).fetch("PackJob")
    assert_equal "::Crate", wrapped(selves: ["Shop::Crate"]).fetch("PackJob")
  end

  def test_a_local_can_hold_self_on_one_branch_before_enqueue
    source = format(SENDER, "").sub("class Sender", "class Crate").sub("PackJob.perform_later(1)", "item = any ? self : Crate.new; PackJob.perform_later(item)")
    infer = lambda do |text, type, late = ""|
      types({ "app/models/sender.rb" => text, "test/extra.rb" => late }, selves: ["Crate"], passes: type).fetch("PackJob")
    end
    assert_equal "::Crate", infer.call(source, "((::Crate & ::Crate::_Unsaved) | self)")
    assert_equal "::Crate", infer.call(source, "(self | ::Crate)")
    assert_nil infer.call(source, "(::Unknown | self)")
    assert_nil infer.call(source, "((::Unknown & ::Unknown::_Unsaved) | self)")
    assert_nil infer.call(source, "((::Crate & ::Other::_Unsaved) | self)")
    assert_nil infer.call(source, "(self | ::String)")
    # Reflect checks booted methods. A later replacement invalidates the record.
    assert_nil infer.call(source, "(self | ::Crate)", "class Crate; def to_global_id(*) = nil; end")
    assert_nil infer.call(source.sub("def go", "def self.go"), "(self | ::Crate)")
    assert_nil infer.call(source.sub("class Crate", "class Other"), "(self | ::Crate)")
  end

  def test_a_subclass_can_change_the_global_id_of_self_after_boot
    source = format(SENDER, "").sub("class Sender", "class Crate").sub("PackJob.perform_later(1)", "item = any ? self : Other.first!; PackJob.perform_later(item)")
    records = { "::Gift" => Set["Gift", "Crate", "ApplicationRecord"], "::Other" => Set["Other", "ApplicationRecord"] }
    infer = lambda do |late, indexed = {}|
      types({ "app/models/sender.rb" => source, "test/extra.rb" => late }, selves: %w[Crate Gift], records:, indexed:, passes: "(self | ::Other)").fetch("PackJob")
    end
    missing = types({ "app/models/sender.rb" => source }, selves: %w[Crate Gift], records: records.except("::Gift"), model_count: 3, passes: "(self | ::Other)")
    assert_nil missing.fetch("PackJob")
    assert_equal "::Crate | ::Other", infer.call("")
    assert_equal "::Crate | ::Other", infer.call("class Printer; def initialize; end; end")
    assert_nil infer.call("class Surprise < Crate; class << self; def alternate(*) = Tag.first!; alias find alternate; end; end")
    assert_nil infer.call('class Surprise < Crate; define_method("to_global_" + "id") { |*| Tag.first!.to_gid }; end')
    assert_nil infer.call("class Surprise < Crate; class << self; alias_method :find, :alternate; end; end")
    assert_nil infer.call("class Gift; class << self; alias find alternate; end; end")
    assert_nil infer.call("Parent = Crate; class Surprise < Parent; end")
    migration = "class AddShelf < ActiveRecord::Migration[8.1]; end"
    assert_nil infer.call(migration)
    assert_nil infer.call(migration, "ActiveRecord::Migration[8.1]" => "Crate")
    assert_equal "::Crate | ::Other", infer.call(migration, "ActiveRecord::Migration[8.1]" => "ActiveRecord::Migration::Current")
    assert_nil infer.call("class Surprise < choose_parent; end")
    body = "{ class << self; def alternate(*) = Tag.first!; alias find alternate; end }"
    assert_nil infer.call("Surprise = (Class).new(Crate) #{body}")
    assert_nil infer.call("Maker = Class; Surprise = Maker.new(Crate) #{body}")
    assert_nil infer.call("Maker = Class; parent = Crate; Surprise = Maker.new(parent) #{body}")
    assert_nil infer.call("Surprise = Object.class.new(Crate) #{body}")
    assert_nil infer.call("Surprise = Object.class.new((Crate)) #{body}")
    assert_nil infer.call("Surprise = Object.class.public_send(:new, Crate) #{body}")
    assert_equal "::Crate | ::Other", infer.call("Temporary = Class.new")
    assert_nil infer.call("Surprise = Class.new(Crate)")
    assert_nil infer.call("class Gift; def self.find(*) = Tag.first!; end")
    assert_nil infer.call("class Surprise < Crate; def self.find(*) = Tag.first!; end")
    assert_nil infer.call("class Gift; alias to_global_id special_id; end")
    assert_nil infer.call("class Gift; def to_global_id(*) = Tag.first!.to_global_id; end")
    assert_nil infer.call("class Surprise < Crate; def to_global_id(*) = Tag.first!.to_global_id; end")
  end

  private

  def wrapped(text: WRAP, line: "", places: ["app/jobs/pack_job.rb:2"], more: [], selves: [], passes: "::Integer")
    types({ "app/models/sender.rb" => format(SENDER, line), "app/jobs/pack_job.rb" => text }, more, wrapped: { "::PackJob" => places }, selves:, passes:)
  end

  def call(klass, type, way = "perform_later")
    named(6, way, klass, type, "::#{klass}.#{way}")
  end

  def bare(name, path)
    P::Call.new(path: path, line: 2, name: name, kind: "untyped", receiver: nil, receiver_type: nil, reached: [], arguments: [["str", "::String"]], keywords: {}, spread: nil)
  end

  def named(line, name, klass, type, reached)
    P::Call.new(path: "app/models/sender.rb", line: line, name: name, kind: "typed", receiver: "const", receiver_type: "singleton(::#{klass})",
                reached: [reached], arguments: type ? [["x", type]] : [], keywords: {}, spread: nil)
  end

  # The type of the parameter of each job and mailer, nil where it has none.
  def types(texts, more = [], wrapped: {}, selves: [], records: {}, model_count: records.size + 1, indexed: {}, passes: "::Integer")
    size = [Sigfactory::Facts::Parameter.new(kind: "req", name: "size")]
    runs = ->(name) { P::Method.new(owner: "::#{name}", name: "perform", parameters: size, callers: ["::#{name}"], open: nil) }
    mailer = P::Method.new(owner: "::PackMailer", name: "packed", parameters: size, callers: ["::PackMailer"], open: nil, forwarders: ["::PackMailer.packed"])
    family = lambda do |names|
      Sigfactory::Performed::Family.new(below: names.to_h { ["::#{_1}", ["::#{_1}"]] }, homes: names.to_h { ["::#{_1}", Set["::#{_1}"]] })
    end
    names = %w[PackJob CrateJob PackMailer Sender Parcel Widens Widens::ClassMethods Other Other::ClassMethods ClassMethods Low Wide Between Outer Class Kernel] + selves
    wide = "module Wide\n  def weigh = 1\nend\nmodule Between\n  def arguments = []\nend\nmodule Outer\n  include Between\nend\n"
    performed = Sigfactory::Performed.new(jobs: [runs.("PackJob"), runs.("CrateJob")], mailers: [mailer], jobs_of: family.(%w[PackJob CrateJob]), mailers_of: family.(%w[PackMailer]),
      lent: {}, selves: names.to_h { ["::#{_1}", "::#{_1}"] }, records: { "::Crate" => Set["Crate", "ApplicationRecord"] }.merge(records), model_count:, indexed:, texts: texts.merge("app/models/wide.rb" => wide), unread: {}, spoken: {}, wrapped:)
    calls = [named(3, "perform_later", "PackJob", passes, "::PackJob.perform_later"), named(4, "packed", "PackMailer", "::Integer", "::PackMailer.packed"),
             named(5, "perform_later", "CrateJob", "::Crate", "::CrateJob.perform_later"), *more]
    performed.decide(calls, [], {}, {}, {}).to_h { [_1.owner.delete_prefix("::"), _1.type] }
  end
end
