# Writes one probe case file per form to s/, each with a typed control. Run in an empty folder.
# The app and a library hold a constant of one name: PRE_CONTENT_STRINGS of TagHelper (a Hash in a module), SECONDS_PER_HOUR of Duration (an Integer in a class).
require "fileutils"
FileUtils.mkdir_p("s")
TH = "ActionView::Helpers::TagHelper"; DU = "ActiveSupport::Duration"
BASE = "class BoxBase\n  PRE_CONTENT_STRINGS = \"x\"\n  SECONDS_PER_HOUR = \"x\"\n  def keep = PRE_CONTENT_STRINGS\nend\n"
def form(name, target, run, files)
  files = { "app/models/box_base.rb" => BASE, "app/models/plain_box.rb" => "class PlainBox\n  LIMIT_OF_BOX = \"x\"\n  def plain = LIMIT_OF_BOX\nend\n" }.merge(files)
  File.write("s/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{files.inspect} }.freeze\nRUN = #{"(Rails.application.eager_load!; #{run})".inspect}\nCASES = [[#{name.inspect}, nil, \":odd\", #{target.inspect}], [#{"#{name} control".inspect}, nil, '\"x\"', \"PlainBox#plain\"]].freeze\n")
end
one = ->(name, body, run = "OddBox.new.odd", more = {}) { form(name, "OddBox#odd", run, { "app/models/odd_box.rb" => body }.merge(more)) }
R = "def odd = PRE_CONTENT_STRINGS"; S = "def odd = SECONDS_PER_HOUR"
one["plain", "class OddBox < BoxBase\n  #{R}\nend\n"]
one["mixed_below", "class OddBox < BoxBase\n  include #{TH}\n  #{R}\nend\n"]
one["mixed_late", "class OddBox < BoxBase\n  #{R}\n  def self.go = include(#{TH})\nend\n", "OddBox.go; OddBox.new.odd"]
one["mixed_late_elsewhere", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "class OddMix\n  def self.go = OddBox.include(#{TH})\nend\n"]
one["mixed_late_name", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "class OddMix\n  def self.go = OddBox.send(:include, #{TH})\nend\n"]
one["mixed_late_local", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "class OddMix\n  def self.go\n    any = #{TH}\n    OddBox.include(any)\n  end\nend\n"]
one["mixed_late_list", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "class OddMix\n  ALL = [#{TH}].freeze\n  def self.go = ALL.each { |any| OddBox.include(any) }\nend\n"]
one["mixed_late_symbol", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "class OddMix\n  def self.go = [#{TH}].each(&OddBox.method(:include))\nend\n"]
one["mixed_late_below", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "module OddMix\n  include #{TH}\n  def self.go = OddBox.include(self)\nend\n"]
one["mixed_late_helpers", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "class OddMix\n  def self.go = OddBox.include(ActionView::Helpers)\nend\n"]
one["mixed_late_append", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "class OddMix\n  def self.go = #{TH}.send(:append_features, OddBox)\nend\n"]
one["mixed_late_concern", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "module OddMix\n  extend ActiveSupport::Concern\n  included { include #{TH} }\n  def self.go = OddBox.include(self)\nend\n"]
form("nested_reopen", "#{DU}#odd_time", "5.minutes.odd_time", "app/models/odd_shared.rb" => "module OddShared\n  SECONDS_PER_HOUR = \"x\"\n  class #{DU}\n    def odd_time = SECONDS_PER_HOUR\n  end\nend\n")
one["nested_app", "class OddBox < #{DU}\n  def initialize = super(1, {})\nend\nmodule OddShared\n  SECONDS_PER_HOUR = \"x\"\n  class ::OddBox\n    #{S}\n  end\nend\n"]
one["nested_app_low", "module OddOut\n  SECONDS_PER_HOUR = \"x\"\n  class Low < #{DU}\n    def initialize = super(1, {})\n    SECONDS_PER_HOUR = \"y\"\n    #{S}\n  end\nend\nclass OddBox\n  def odd = OddOut::Low.new.odd\nend\n"]
one["class_new", "class OddBox < BoxBase\n  KIND = Class.new(#{DU}) { def odd = self.class::SECONDS_PER_HOUR }\n  def odd = KIND.new(1, {}).odd\nend\n"]
one["by_self_class", "class OddBox < BoxBase\n  def odd = self.class::PRE_CONTENT_STRINGS\nend\nclass OddLow < OddBox\n  include #{TH}\nend\n", "OddLow.new.odd"]
one["by_path", "class OddBox\n  def odd = OddLow::PRE_CONTENT_STRINGS\nend\n", "OddBox.new.odd", "app/models/odd_low.rb" => "class OddLow < BoxBase\n  include #{TH}\nend\n"]
one["by_path_alias", "class OddBox\n  KIND = Class.new(BoxBase) { include #{TH} }\n  def odd = KIND::PRE_CONTENT_STRINGS\nend\n"]
one["by_path_late", "class OddBox\n  def odd = OddLow::PRE_CONTENT_STRINGS\nend\n", "OddLow.go; OddBox.new.odd", "app/models/odd_low.rb" => "class OddLow < BoxBase\n  def self.go = include(#{TH})\nend\n"]
one["singleton", "class OddBox < BoxBase\n  def odd = any.odd\n  def any\n    one = BoxBase.new\n    one.extend(#{TH})\n    class << one\n      #{R}\n    end\n    one\n  end\nend\n"]
one["class_side", "class OddBox < BoxBase\n  extend #{TH}\n  class << self\n    #{R}\n  end\n  def odd = self.class.odd\nend\n"]
one["prepended", "class OddBox < BoxBase\n  prepend #{TH}\n  PRE_CONTENT_STRINGS = \"x\"\n  #{R}\nend\n"]
one["prepended_path", "class OddBox < BoxBase\n  prepend #{TH}\n  PRE_CONTENT_STRINGS = \"x\"\n  def odd = OddBox::PRE_CONTENT_STRINGS\nend\n"]
one["removed", "class OddBox < BoxBase\n  include #{TH}\n  PRE_CONTENT_STRINGS = \"x\"\n  #{R}\n  def self.go = send(:remove_const, :PRE_CONTENT_STRINGS)\nend\n", "OddBox.go; OddBox.new.odd"]
one["class_eval_text", "class OddBox < BoxBase\n  include #{TH}\n  class_eval(\"#{R}\")\nend\n"]
one["lib_unloaded", "class OddBox\n  def odd\n    require Rails.root.join(\"lib/odd_low\").to_s\n    OddLow.new.odd\n  end\nend\n", "OddBox.new.odd", "lib/odd_low.rb" => "class OddLow < BoxBase\n  include #{TH}\n  #{R}\nend\n"]
one["object_const", "class OddBox < BoxBase\n  #{R}\nend\n", "OddMix.go; OddBox.new.odd", "app/models/odd_mix.rb" => "class OddMix\n  def self.go = BoxBase.include(#{TH}).send(:remove_const, :PRE_CONTENT_STRINGS)\nend\n"]
