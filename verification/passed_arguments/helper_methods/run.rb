# Each form: files beside a controller that hands `hmtag` and `hmplain` to its
# views. Prints the parameters the views' method gets. ruby run.rb [FORM...]
require "tmpdir"
require "fileutils"
$LOAD_PATH.unshift(File.join(Dir.pwd, "test"), File.join(Dir.pwd, "lib"))
ENV["MT_NO_AUTORUN"] = "1"
require "minitest"
require "test_helper"
D = "class DeskController < ActionController::Base\n  helper_method :hmtag, :hmplain\n%s\n  def hmtag(size) = size.to_s\n  def hmplain(size) = size.to_s\nend\n"
C = "app/controllers/desk_controller.rb"
I = "config/initializers/odd.rb"
LOUD = "module Loud\n  def hmtag(*sizes) = sizes.join\nend\n"
def base(more = "") = { C => format(D, more) }
NODEF = "class DeskController < ActionController::Base\n  helper_method :hmtag, :hmplain\n  def hmplain(size) = size.to_s\nend\n"
F = {
  "a0_control" => base,
  "a1_low" => base.merge("app/controllers/low_controller.rb" => "class LowController < DeskController\n  def hmtag(*s) = s.join\nend\n"),
  "a2_extend_object" => base("  before_action { extend Loud }").merge("app/models/loud.rb" => LOUD),
  "a3_singleton_include" => base("  before_action { singleton_class.prepend(Loud) }").merge("app/models/loud.rb" => LOUD),
  "a4_class_new" => base.merge("lib/anon.rb" => "ANON_DESK = Class.new(DeskController) { def hmtag(*s) = s.join }\n"),
  "a5_late_include" => { C => NODEF, "app/controllers/concerns/calm.rb" => "module Calm\n  def hmtag(size) = size.to_s\nend\n", "app/models/loud.rb" => LOUD,
                         I => "Rails.application.config.to_prepare { DeskController.include(Calm) }\n", "app/models/later.rb" => "class Later\n  def self.go = DeskController.include(Loud)\nend\n" },
  "a6_late_prepend" => base.merge("app/models/loud.rb" => LOUD, "app/models/later.rb" => "class Later\n  def self.go = DeskController.prepend(Loud)\nend\n"),
  "a7_late_prepend_low" => base.merge("app/controllers/low_controller.rb" => "class LowController < DeskController\nend\n", "app/models/loud.rb" => LOUD, "app/models/later.rb" => "class Later\n  def self.go = LowController.prepend(Loud)\nend\n"),
  "a8_unloaded_low" => base.merge("lib/late_low.rb" => "class LateLowController < DeskController\n  def hmtag(*s) = s.join\nend\n"),
  "a9_unloaded_module" => base.merge("lib/late_low.rb" => "module Roaring\n  def hmtag(*s) = s.join\nend\nclass LateLowController < DeskController\n  include Roaring\nend\n"),
  "b1_view_extend" => base.merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  before_action { view_context.extend(DeskController::HelperMethods) }\n  def hmtag(*s) = s.join\nend\n"),
  "b2_helper_module" => base.merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  helper DeskController::HelperMethods\n  def hmtag(*s) = s.join\nend\n"),
  "b3_helper_helpers" => base.merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  helper DeskController._helpers\n  def hmtag(*s) = s.join\nend\n"),
  "b4_late_helper" => base.merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def hmtag(*s) = s.join\nend\n", "app/models/later.rb" => "class Later\n  def self.go = OtherController.helper(DeskController::HelperMethods)\nend\n"),
  "b5_late_helper_computed" => base.merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def hmtag(*s) = s.join\nend\n", "app/models/later.rb" => "class Later\n  def self.go(from) = OtherController.helper(from._helpers)\nend\n"),
  "b6_included_in_helper" => base.merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def hmtag(*s) = s.join\nend\n", "app/helpers/shared_helper.rb" => "module SharedHelper\n  include DeskController::HelperMethods\nend\n"),
  "b7_controller_changed" => base.merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def hmtag(*s) = s.join\nend\n", "app/models/later.rb" => "class Later\n  def self.go(view) = view.assign_controller(OtherController.new)\nend\n"),
  "b8_def_controller" => base.merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def hmtag(*s) = s.join\nend\n", "app/helpers/shared_helper.rb" => "module SharedHelper\n  def controller = OtherController.new\nend\n"),
  "c1_anon_module" => { C => NODEF.sub("  def hmplain", "  include(Module.new { def hmtag(*s) = s.join })\n  def hmplain") },
  "c2_alias" => { C => NODEF.sub("  def hmplain", "  def wide(*s) = s.join\n  alias_method :hmtag, :wide\n  def hmplain") },
  "c3_define_method" => { C => NODEF.sub("  def hmplain", "  define_method(:hmtag) { |*s| s.join }\n  def hmplain") },
  "c4_reopened_helpers" => base("").merge(I => "Rails.application.config.to_prepare { DeskController::HelperMethods.module_eval { def hmtag(*s) = s.join } }\n"),
  "c5_reopened_late" => base("").merge("app/models/later.rb" => "class Later\n  def self.go = DeskController._helpers.module_eval { def hmtag(*s) = s.join }\nend\n"),
  "c6_const_get" => base("").merge("app/models/later.rb" => "class Later\n  def self.go = DeskController.const_get(:HelperMethods).define_method(:hmtag) { |*s| s.join }\nend\n"),
  "c7_undef_missing" => base("").merge("app/controllers/low_controller.rb" => "class LowController < DeskController\n  undef_method :hmtag\n  def method_missing(name, *s) = name == :hmtag ? s.join : super\n  def respond_to_missing?(name, all = false) = name == :hmtag || super\nend\n"),
  "c8_remove_late" => base("").merge("app/controllers/desk_controller.rb" => format(D.sub("ActionController::Base", "WideController"), ""), "app/controllers/wide_controller.rb" => "class WideController < ActionController::Base\n  def method_missing(name, *s) = name == :hmtag ? s.join : super\nend\n", "app/models/later.rb" => "class Later\n  def self.go = DeskController.remove_method(:hmtag)\nend\n"),
  "c9_singleton_send" => base("  before_action { define_singleton_method(:hmtag) { |*s| s.join } }"),
  "d1_singleton_class" => base("  before_action { class << self; def hmtag(*s) = s.join; end }"),
  "d2_computed_singleton" => base("  before_action { define_singleton_method(action_name) { |*s| s.join } }"),
  "d3_eval_object" => base("  before_action { instance_eval(\"def hmtag(*s) = s.join\") }"),
  "d4_sibling_concern" => { C => "class DeskController < ActionController::Base\n  include Tagged\n  helper_method :hmplain\n  def hmtag(size) = size.to_s\n  def hmplain(size) = size.to_s\nend\n",
                            "app/controllers/concerns/tagged.rb" => "module Tagged\n  extend ActiveSupport::Concern\n  included { helper_method :hmtag }\nend\n",
                            "app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  include Tagged\n  def hmtag(*s) = s.join\nend\n" },
  "d5_low_concern" => base("").merge("app/controllers/concerns/tagged.rb" => "module Tagged\n  extend ActiveSupport::Concern\n  included { define_method(:hmtag) { |*s| s.join } }\nend\n", "app/controllers/low_controller.rb" => "class LowController < DeskController\n  include Tagged\nend\n"),
  "d6_keywords" => { C => NODEF.sub("  def hmplain", "  def hmtag(size, name: nil, **more, &block) = [size, name, more].to_s\n  def hmplain") },
  "d7_dots" => { C => NODEF.sub("  def hmplain", "  def hmtag(...) = format(...)\n  def hmplain") },
  "d8_test_low" => base("").merge("test/low_test.rb" => "class TestLowController < DeskController\n  def hmtag(*s) = s.join\nend\n"),
  "d9_descendants" => base("").merge("app/controllers/low_controller.rb" => "class LowController < DeskController\nend\n", "app/models/loud.rb" => LOUD, "app/models/later.rb" => "class Later\n  def self.go = DeskController.descendants.each { |klass| klass.prepend(Loud) }\nend\n"),
  "e1_view_subclass" => base("").merge("app/models/later.rb" => "class Later\n  def self.go = Class.new(ActionView::Base) { include DeskController::HelperMethods }\nend\n"),
  "e2_def_in_def" => base("").merge("app/controllers/low_controller.rb" => "class LowController < DeskController\n  def widen\n    def hmtag(*s) = s.join\n  end\nend\n")
}.freeze
names = ARGV.empty? ? F.keys : ARGV
queue = Queue.new
names.each { queue << _1 }
3.times.map do
  Thread.new do
    while (name = (queue.pop(true) rescue nil))
      line = Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        config = File.join(dir, "config/sigfactory.rb")
        File.write(config, "#{File.read(config)}\nSigfactory.infer_types = true\n")
        F.fetch(name).each { |path, text| FileUtils.mkdir_p(File.dirname(File.join(dir, path))); File.write(File.join(dir, path), text) }
        out = `cd #{dir} && BUNDLE_GEMFILE= ruby -W0 -e 0; cd #{Dir.pwd} && bundle exec ruby -Itest -Ilib -e 'ENV["MT_NO_AUTORUN"]="1"; require "test_helper"; p Shop.sigfactory(ARGV[0], "rbs")' #{dir} 2>&1`
        file = File.join(dir, "sig/sigfactory/desk_controller/helper_methods.rbs")
        text = File.exist?(file) ? File.read(file) : "NOFILE #{out[-400..]}"
        text.start_with?("NOFILE") ? text : %w[hmtag hmplain].map { |m| text[/def #{m}: .*/].to_s }.join("   |   ")
      end
      puts "#{name}: #{line}"
      $stdout.flush
    end
  end
end.each(&:join)
puts "END"
