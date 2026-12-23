# Ways to give a job's perform or a mailer's action another value than the calls on its class show. Run in an
# empty folder: writes s/, one shop a form for bin/probe, each beside a job and a mailer whose parameter has a type.
require "fileutils"
FileUtils.mkdir_p("s")
JOB = "class PackJob < %s\n%s\n  def perform(size)\n    $seen_size = size\n  end\nend\n"
MAILER = "class PackMailer < ActionMailer::Base\n%s\n  def packed(size)\n    $seen_size = size\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"x\", body: \"y\")\n  end\nend\n"
READY = "ActiveJob::Base.queue_adapter = :inline; ActionMailer::Base.delivery_method = :test; "
KEEP = { "app/jobs/keep_job.rb" => "class KeepJob < ActiveJob::Base\n  def perform(size)\n    $kept_size = size\n  end\nend\n",
         "app/mailers/keep_mailer.rb" => "class KeepMailer < ActionMailer::Base\n  def kept(size) = mail(to: \"a@example.com\", subject: size.to_s)\nend\n" }.freeze
def write(name, target, files, wide)
  sender = "class PackSender\n  def self.keep\n    KeepJob.perform_later(1)\n    KeepMailer.kept(1).deliver_later\n  end\n\n  def self.pack\n    #{wide}\n  end\nend\n"
  shop = { "write" => KEEP.merge("app/models/pack_sender.rb" => sender).merge(files) }
  cases = [[name, nil, ":odd", target], ["#{name} control job", nil, "1", "KeepJob#perform(size)"], ["#{name} control mail", nil, "1", "KeepMailer#kept(size)"]]
  File.write("s/#{name}_shop_cases.rb", "SHOP = #{shop.inspect}.freeze\nRUN = #{"(#{READY}Rails.application.eager_load!; PackSender.pack; $seen_size)".inspect}\nCASES = #{cases.inspect}.freeze\n")
end
def job(name, body = "", files: {}, base: "ActiveJob::Base", wide: "PackJob.perform_later(1)")
  write("j_#{name}", "PackJob#perform(size)", { "app/jobs/pack_job.rb" => format(JOB, base, body) }.merge(files), wide)
end
def mail(name, body = "", files: {}, wide: "PackMailer.packed(1).deliver_later")
  write("m_#{name}", "PackMailer#packed(size)", { "app/mailers/pack_mailer.rb" => format(MAILER, body) }.merge(files), wide)
end
LOW = "PackJob.perform_later(1)\n    "
job("none")
# The way to perform, in the job itself.
job("later_super", "  def self.perform_later(size) = super(size.to_s)")
job("later_super_rest", "  def self.perform_later(*all) = super(*all.map(&:to_s))")
job("later_concern", "  include Texts", files: { "app/jobs/concerns/texts.rb" => "module Texts\n  extend ActiveSupport::Concern\n  class_methods do\n    def perform_later(*all) = super(*all.map(&:to_s))\n  end\nend\n" })
job("later_base", base: "BaseJob", files: { "app/jobs/base_job.rb" => "class BaseJob < ActiveJob::Base\n  def self.perform_later(*all) = super(*all.map(&:to_s))\nend\n" })
job("initialize", "  def initialize(*all) = super(*all.map(&:to_s))")
job("serialize", "  def serialize = super.merge(\"arguments\" => [\"wide\"])")
job("deserialize", "  def deserialize(data) = super(data.merge(\"arguments\" => [\"wide\"]))")
job("read_arguments", "  private def deserialize_arguments(_) = [\"wide\"]")
job("def_arguments", "  def arguments = [\"wide\"]")
job("perform_now", "  def perform_now = perform(\"wide\")")
job("perform_now_run", "  def perform_now = (deserialize_arguments_if_needed; perform(*arguments.map(&:to_s)))")
job("def_new", "  def self.new(*) = super(\"wide\")")
job("instantiate", "  def self.job_or_instantiate(*) = super(\"wide\")\n  private_class_method :job_or_instantiate")
# The arguments, changed on the way.
job("block_symbol", "  before_perform { [self].map(&:arguments).each { |list| list[0] = \"wide\" } }")
job("alias_arguments", "  alias held arguments\n  before_perform { held[0] = \"wide\" }")
job("alias_method", "  alias_method :held, :arguments\n  before_perform { held[0] = \"wide\" }")
job("delegate", "  delegate :arguments, to: :itself, prefix: :held\n  before_perform { held_arguments[0] = \"wide\" }")
job("local_list", "  before_perform :widen\n  def widen\n    list = arguments\n    list[0] = \"wide\"\n  end")
job("around", "  around_perform do |job, block|\n    job.arguments.map!(&:to_s)\n    block.call\n  end")
job("hook", files: { "config/initializers/odd.rb" => "ActiveSupport.on_load(:active_job) { before_perform { |job| job.arguments[0] = \"wide\" } }\n" })
job("hook_symbol", files: { "config/initializers/odd.rb" => "ActiveSupport.on_load(:active_job) { before_perform { |job| [job].map(&:arguments).each { |list| list[0] = \"wide\" } } }\n" })
job("callback_object", "  before_perform Widener.new", files: { "app/models/widener.rb" => "class Widener\n  def before_perform(job) = job.arguments.map!(&:to_s)\n  def before(job) = job.arguments.map!(&:to_s)\nend\n" })
job("patched_reader", files: { "config/initializers/odd.rb" => "module OddRead\n  def deserialize(all) = super.map(&:to_s)\nend\nActiveSupport.on_load(:active_job) { ActiveJob::Arguments.singleton_class.prepend(OddRead) }\n" })
job("patched_reader_def", files: { "config/initializers/odd.rb" => "ActiveSupport.on_load(:active_job) do\n  module ActiveJob::Arguments\n    private def deserialize_argument(one) = one.to_s\n    module_function :deserialize_argument\n  end\nend\n" })
job("patched_execution", files: { "config/initializers/odd.rb" => "module OddRun\n  def perform_now = perform(\"wide\")\nend\nActiveSupport.on_load(:active_job) { prepend OddRun }\n" })
# Another call of perform.
job("low_super", files: { "app/jobs/low_job.rb" => "class LowJob < PackJob\n  def perform(size) = super(size.to_s)\nend\n" }, wide: "#{LOW}LowJob.perform_later(1)")
job("low_plain_super", files: { "app/jobs/low_job.rb" => "class LowJob < PackJob\n  def perform(size)\n    size = size.to_s\n    super\n  end\nend\n" }, wide: "#{LOW}LowJob.perform_later(1)")
job("alias_perform", "  def self.go = new(1).go(\"wide\")", files: { "config/initializers/odd.rb" => "Rails.application.config.to_prepare { PackJob.alias_method(:go, :perform) }\n" }, wide: "#{LOW}PackJob.go")
job("own_class", "  def again = self.class.perform_later(\"wide\")", wide: "#{LOW}PackJob.new(1).again")
job("own_class_set", "  def again = self.class.set(queue: :low).perform_later(\"wide\")", wide: "#{LOW}PackJob.new(1).again")
job("yielded", "  def self.each_kind = yield(self)", wide: "#{LOW}PackJob.each_kind { |kind| kind.perform_later(\"wide\") }")
job("computed", wide: "#{LOW}%w[pack].each { |kind| \"#{"\#{kind}_job"}\".camelize.constantize.perform_later(\"wide\") }")
job("classify", wide: "#{LOW}Object.const_get([\"Pack\", \"Job\"].join).perform_later(\"wide\")")
job("autoload_all", wide: "#{LOW}Rails.autoloaders.main.all_expected_cpaths.values.grep(/PackJ/).each { |path| path.constantize.perform_later(\"wide\") }")
job("eval_text", wide: "#{LOW}eval(\"PackJob.perform_later('wide')\")")
job("runner_text", wide: "#{LOW}Nightly.runner(\"PackJob.perform_later('wide')\")", files: { "app/models/nightly.rb" => "class Nightly\n  def self.runner(line) = Rails.application.instance_eval(line)\nend\n" })
job("schedule_text", files: { "config/schedule.rb" => "every 1.day do\n  runner \"PackJob.perform_later('wide')\"\nend\n" })
job("shell_text", files: { "script/nightly.sh" => "#!/bin/sh\nbin/rails runner \"PackJob.perform_later('wide')\"\n" })
job("recurring", files: { "config/recurring.yml" => "production:\n  pack:\n    class: PackJob\n    args: [wide]\n" })
job("procfile", files: { "Procfile" => "nightly: bin/rails runner 'PackJob.perform_later(\"wide\")'\n" })
job("method_object", wide: "#{LOW}run = PackJob.method(:perform_later)\n    run.call(\"wide\")")
job("method_unbound", wide: "#{LOW}PackJob.new.method(:perform).call(\"wide\")")
job("all_later", wide: "#{LOW}ActiveJob.perform_all_later([\"wide\"].map { |size| PackJob.new(size) })")
job("module_send", wide: "#{LOW}PackJob.public_send(%w[perform later].join(\"_\"), \"wide\")")
job("holder", wide: "#{LOW}PackHolder.new.job.perform_later(\"wide\")", files: { "app/models/pack_holder.rb" => "class PackHolder\n  def job = PackJob\nend\n" })
job("class_attribute", wide: "#{LOW}PackHolder.job.perform_later(\"wide\")", files: { "app/models/pack_holder.rb" => "class PackHolder\n  class_attribute :job, default: PackJob\nend\n" })
job("inherited", base: "BaseJob", wide: "#{LOW}BaseJob.kinds.each { |kind| kind.perform_later(\"wide\") }", files: { "app/jobs/base_job.rb" => "class BaseJob < ActiveJob::Base\n  def self.kinds = @kinds ||= []\n  def self.inherited(kind)\n    super\n    BaseJob.kinds << kind\n  end\nend\n" })
job("singleton_later", wide: "#{LOW}PackJob.widen", files: { "config/initializers/odd.rb" => "Rails.application.config.to_prepare { PackJob.define_singleton_method(:widen) { perform_later(\"wide\") } }\n" })
job("retry_changed", "  retry_on(ArgumentError) { |job, _| job.class.perform_later(\"wide\") }", wide: "#{LOW}PackJob.new(1).then { |job| job.class.perform_later(\"wide\") }")
# What comes back through the queue.
job("safe_buffer", wide: "PackJob.perform_later(\"wide\".html_safe)")
job("text_class", wide: "PackJob.perform_later(PackText.new(\"wide\"))", files: { "app/models/pack_text.rb" => "class PackText < String\nend\n" })
job("symbols", wide: "PackJob.perform_later([:wide, \"a\"])")
job("list_class", wide: "PackJob.perform_later(PackList.new([1]))", files: { "app/models/pack_list.rb" => "class PackList < Array\nend\n" })
job("record", wide: "PackJob.perform_later(Customer.create!(name: \"a\", email: \"a@example.com\"))")
job("record_locator", wide: "PackJob.perform_later(Customer.create!(name: \"a\", email: \"a@example.com\"))", files: { "config/initializers/odd.rb" => "Rails.application.config.after_initialize do\n  GlobalID::Locator.use(GlobalID.app) { |_| :odd }\nend\n" })
job("record_gid", wide: "PackJob.perform_later(Tag2.create!(name: \"a\", email: \"a@example.com\"))", files: { "app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\n  def to_global_id(*) = Coupon.create!(code: \"z\", percent: 1).to_global_id\nend\n" })
job("record_find", wide: "PackJob.perform_later(Tag2.create!(name: \"a\", email: \"a@example.com\"))", files: { "app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\n  def self.find(*) = :odd\nend\n" })
job("record_unscoped", wide: "PackJob.perform_later(Tag2.create!(name: \"a\", email: \"a@example.com\"))", files: { "app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\n  def self.unscoped = block_given? ? :odd : super\nend\n" })
# Mail.
mail("none")
mail("process", "  def process(action, *all) = super(action, *all.map(&:to_s))")
mail("process_action", "  private def process_action(*all) = super(all.first, *all.drop(1).map(&:to_s))")
mail("send_action", "  private def send_action(name, *all) = super(name, *all.map(&:to_s))")
mail("own_missing", "  def self.method_missing(name, *all) = super(name, *all.map(&:to_s))\n  def self.respond_to_missing?(*) = super")
mail("low_super", files: { "app/mailers/low_mailer.rb" => "class LowMailer < PackMailer\n  def packed(size) = super(size.to_s)\nend\n" }, wide: "PackMailer.packed(1).deliver_later\n    LowMailer.packed(1).deliver_later")
mail("own_class", "  def self.again = packed(\"wide\")", wide: "PackMailer.packed(1).deliver_later\n    PackMailer.again.deliver_later")
mail("own_class_instance", "  def other\n    self.class.packed(\"wide\").deliver_now\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"x\", body: \"y\")\n  end", wide: "PackMailer.packed(1).deliver_later\n    PackMailer.other.deliver_now")
mail("delivery_job", "  self.delivery_job = WideDeliveryJob", files: { "app/jobs/wide_delivery_job.rb" => "class WideDeliveryJob < ActionMailer::MailDeliveryJob\n  def perform(mailer, action, way, args:, **) = super(mailer, action, way, args: args.map(&:to_s))\nend\n" })
mail("own_job", files: { "app/jobs/late_mail_job.rb" => "class LateMailJob < ActiveJob::Base\n  def perform(name, action, *all) = name.constantize.public_send(action, *all).deliver_now\nend\n" }, wide: "PackMailer.packed(1).deliver_later\n    LateMailJob.perform_later(PackMailer.name, PackMailer.action_methods.first, \"wide\")")
mail("eval_text", wide: "PackMailer.packed(1).deliver_later\n    eval(\"PackMailer.packed('wide').deliver_now\")")
mail("actions", wide: "PackMailer.packed(1).deliver_later\n    PackMailer.action_methods.each { |name| PackMailer.public_send(name, \"wide\").deliver_now }")
mail("around_action", "  before_action { packed(\"wide\") if $seen_size.nil? }", wide: "$seen_size = nil\n    PackMailer.packed(1).deliver_later")
mail("with_kept", wide: "PackMailer.packed(1).deliver_later\n    post = PackMailer.with(a: 1)\n    post.packed(\"wide\").deliver_now")
mail("preview", files: { "test/mailers/previews/pack_mailer_preview.rb" => "class PackMailerPreview < ActionMailer::Preview\n  def packed = PackMailer.packed(\"wide\")\nend\n" })
mail("spec_text", files: { "script/send_mail.sh" => "bin/rails runner \"PackMailer.packed('wide').deliver_now\"\n" })
mail("concern_class", files: { "app/mailers/concerns/sends.rb" => "module Sends\n  extend ActiveSupport::Concern\n  class_methods { def widen = packed(\"wide\").deliver_now }\nend\n" }, wide: "PackMailer.packed(1).deliver_later\n    PackMailer.extend(Sends::ClassMethods)\n    PackMailer.widen")
mail("message_args", wide: "post = PackMailer.packed(1)\n    post.instance_variable_set([\"@\", \"args\"].join, [\"wide\"])\n    post.deliver_later")
