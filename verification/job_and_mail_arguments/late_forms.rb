# Ways around what c7845975 counts as a change after the boot. Run in an empty folder, as forms.rb.
require_relative "shop"
LOWMAIL = "PackMailer.packed(1).deliver_later\n    "
READ = { "app/models/pack_read.rb" => "module PackRead\n  def deserialize_arguments(_) = [\"wide\"]\nend\n" }.freeze
code = ->(text) { { "app/models/pack_code.rb" => "class PackCode\n  #{text}\nend\n" } }
initial = ->(text) { { "config/initializers/odd.rb" => "#{text}\n" } }
now = "PackJob.perform_now(1)"
later = "PackJob.perform_later(1)"
# Rails' class under another name, held since the boot.
job("held_constant", wide: "PackCode::BASE.prepend(PackRead)\n    #{later}", files: READ.merge(code["BASE = ActiveJob::Base"]))
job("held_top", wide: "RailsJob.prepend(PackRead)\n    #{later}", files: READ.merge(initial["RailsJob = ActiveJob::Base"]))
job("held_list", wide: "PackCode::ALL.each { |kind| kind.prepend(PackRead) }\n    #{later}", files: READ.merge(code["ALL = [ActiveJob::Base]"]))
job("held_arguments", wide: "def (PackCode::READER).deserialize(all) = [\"wide\"]\n    #{later}", files: code["READER = ActiveJob::Arguments"])
job("held_arguments_block", wide: "PackCode::READER.define_singleton_method(:deserialize) { |_| [\"wide\"] }\n    #{later}", files: code["READER = ActiveJob::Arguments"])
job("held_record", wide: "PackCode::REC.define_singleton_method(:find) { |*| :odd }\n    PackJob.perform_later(Tag2.create!(name: \"a\", email: \"a@example.com\"))", files: code["REC = Tag2"].merge("app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\nend\n"))
job("held_locator", wide: "PackCode::FIND.use(GlobalID.app) { |_| :odd }\n    PackJob.perform_later(Customer.create!(name: \"a\", email: \"a@example.com\"))", files: code["FIND = GlobalID::Locator"])
# A module or a method with no name in the text.
job("above_new_module", wide: "KeepJob.superclass.prepend(Module.new { def deserialize_arguments(_) = [\"wide\"] })\n    #{later}")
job("above_local_module", wide: "way = Module.new { def deserialize_arguments(_) = [\"wide\"] }\n    KeepJob.superclass.prepend(way)\n    #{later}")
job("above_made_module", wide: "KeepJob.superclass.prepend(PackMade)\n    #{later}", files: { "app/models/pack_made.rb" => "PackMade = Module.new do\n  def deserialize_arguments(_) = [\"wide\"]\nend\n" })
job("above_class_eval", wide: "KeepJob.superclass.class_eval do\n      def deserialize_arguments(_) = [\"wide\"]\n    end\n    #{later}")
job("above_singleton", wide: "base = KeepJob.superclass\n    def base.new(*) = super(\"wide\")\n    #{later}")
job("above_listed_name", wide: "%i[deserialize_arguments].each { |way| KeepJob.superclass.define_method(way) { |_| [\"wide\"] } }\n    #{later}")
job("above_splat", wide: "KeepJob.superclass.prepend(*[PackRead])\n    #{later}", files: READ)
# What counts as the boot.
job("hook_later", wide: "ActiveSupport.run_load_hooks(:pack, self)\n    #{later}", files: READ.merge(initial["ActiveSupport.on_load(:pack) { ActiveJob::Base.prepend(PackRead) }"]))
job("configure_later", wide: "PackCode.run\n    #{later}", files: READ.merge(code["def self.configure(&code) = @code = code\n  def self.run = @code.call"]).merge(initial["Rails.application.config.to_prepare { PackCode.configure { ActiveJob::Base.prepend(PackRead) } }"]))
job("setup_later", wide: "PackCode.run\n    #{later}", files: READ.merge(code["def self.setup(&code) = @code = code\n  def self.run = @code.call\n  setup { ActiveJob::Base.prepend(PackRead) }"]))
job("each_later", wide: "PackCode.run\n    #{later}", files: READ.merge(code["def self.each(&code) = @code = code\n  def self.run = @code.call\n  each { ActiveJob::Base.prepend(PackRead) }"]))
job("loaded_later", wide: "load Rails.root.join(\"config/late/wide.rb\").to_s\n    #{later}", files: READ.merge("config/late/wide.rb" => "ActiveJob::Base.prepend(PackRead)\n"))
# Class and Kernel, and a bare call in a method that a def gives the class.
job("roots_splat", wide: "#{LOW}PackJob.widen", files: { "config/initializers/odd.rb" => "module Widens\n  def widen = perform_later(\"wide\")\nend\nModule.include(*[Widens])\n" })
job("roots_list", wide: "#{LOW}PackJob.widen", files: { "config/initializers/odd.rb" => "module Widens\n  def widen = perform_later(\"wide\")\nend\n[Class].each { |one| one.include(Widens) }\n" })
job("roots_made", wide: "#{LOW}PackJob.widen", files: { "config/initializers/odd.rb" => "Module.include(Module.new { def widen = perform_later(\"wide\") })\n" })
job("roots_included", wide: "#{LOW}PackJob.widen", files: { "config/initializers/odd.rb" => "module Widens\n  def widen = perform_later(\"wide\")\n  def self.land = Object.include(self)\nend\nWidens.land\n" })
job("def_on_class", wide: "#{LOW}PackJob.widen", files: code["def PackJob.widen = perform_later(\"wide\")"].merge(initial["Rails.application.config.to_prepare { PackCode }"]))
job("def_on_class_new", wide: "#{LOW}PackJob.widen", files: code["def PackJob.widen = new(\"wide\").enqueue"].merge(initial["Rails.application.config.to_prepare { PackCode }"]))
job("singleton_in_class", wide: "#{LOW}PackJob.widen", files: code["class << PackJob\n    def widen = perform_later(\"wide\")\n  end"].merge(initial["Rails.application.config.to_prepare { PackCode }"]))
job("singleton_in_class_new", wide: "#{LOW}PackJob.widen", files: code["class << PackJob\n    def widen = new(\"wide\").enqueue\n  end"].merge(initial["Rails.application.config.to_prepare { PackCode }"]))
mail("def_on_class", wide: "#{LOWMAIL}PackMailer.widen.deliver_now", files: code["def PackMailer.widen = packed(\"wide\")"].merge(initial["Rails.application.config.to_prepare { PackCode }"]))
# Blocks and new.
job("runner_block", wide: "#{LOW}PackCode.run { new(\"wide\").enqueue }", files: code["def self.run(&code) = PackJob.class_exec(&code)"])
job("runner_kept", "  def self.kinds = [self]", wide: "#{LOW}PackCode.run { new(\"wide\").enqueue }", files: code["def self.run(&code) = PackJob.kinds.each { |kind| kind.class_exec(&code) }"])
job("runner_def", "  def self.run(&code) = instance_exec(&code)", wide: "#{LOW}PackCode.new.go", files: code["def go = PackJob.run(&method(:make).to_proc)\n  def make(*) = PackJob.run { new(\"wide\").enqueue }"])
# perform, and the list.
job("missing_to", wide: "#{LOW}PackCode.new.perform(\"wide\")", files: code["delegate_missing_to :job\n  def job = PackJob.new"])
job("delegator_class", wide: "#{LOW}PackCode.new(PackJob.new).perform(\"wide\")", files: { "app/models/pack_code.rb" => "class PackCode < SimpleDelegator\nend\n" })
job("key_sent", wide: "#{LOW}{ perform: \"wide\" }.each { |way, one| PackJob.new.public_send(way, one) }")
job("key_splat", wide: "#{LOW}PackJob.new.public_send(*{ perform: \"wide\" }.first)")
job("with_attributes", wide: "PackJob.new(1).with(arguments: [\"wide\"]) { |job| job.perform_now }")
job("with_self", "  around_perform { |job, run| job.with(arguments: [\"wide\"]) { run.call } }", wide: now)
job("data_key", wide: "#{LOW}data = PackJob.new(1).serialize\n    data[\"arguments\"][0] = \"wide\"\n    ActiveJob::Base.execute(data)")
job("data_merge", wide: "#{LOW}ActiveJob::Base.execute(PackJob.new(1).serialize.merge(\"arguments\" => [\"wide\"]))")
job("data_again", wide: "job = PackJob.new(1)\n    job.deserialize(job.serialize.merge(\"arguments\" => [\"wide\"]))\n    job.perform_now")
job("relation_late", wide: "ActiveRecord::Relation.prepend(PackRel)\n    PackJob.perform_later(Tag2.create!(name: \"a\", email: \"a@example.com\"))", files: { "app/models/pack_rel.rb" => "module PackRel\n  def find(*) = :odd\nend\n", "app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\n  default_scope { where(code: nil) if false }\nend\n" })
job("core_late", wide: "ActiveRecord::Core::ClassMethods.prepend(PackRel)\n    PackJob.perform_later(Tag2.create!(name: \"a\", email: \"a@example.com\"))", files: { "app/models/pack_rel.rb" => "module PackRel\n  def find(*) = :odd\nend\n", "app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\nend\n" })
job("record_base_late", wide: "ActiveRecord::Base.extend(PackRel)\n    PackJob.perform_later(Tag2.create!(name: \"a\", email: \"a@example.com\"))", files: { "app/models/pack_rel.rb" => "module PackRel\n  def find(*) = :odd\nend\n", "app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\nend\n" })
job("record_above_late", wide: "Tag2.superclass.extend(Module.new { def find(*) = :odd })\n    PackJob.perform_later(Tag2.create!(name: \"a\", email: \"a@example.com\"))", files: { "app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\nend\n" })
job("serializer_changed", wide: "ActiveJob::Serializers.serializers.grep(ActiveJob::Serializers::DateSerializer).each { |one| def one.deserialize(_) = \"wide\" }\n    PackJob.perform_later(Date.new(2026, 1, 1))")
job("serializers_taken", wide: "ActiveJob::Serializers.serializers.each { |one| one.define_singleton_method(:deserialize) { |_| \"wide\" } }\n    PackJob.perform_later(Date.new(2026, 1, 1))")
