# frozen_string_literal: true

# A load hook whose block runs again after the boot, and a loader that hands a
# class to a block, one booted shop a form (ONLY=<name> picks one). `said`
# gives :odd once the second run has mixed Loud in. In the form of bin/probe.
#
# `:action_controller` ran for two classes at the boot, and a library runs it
# again for each further one.
NOTE = "class HookNote\n  def one = 1\n  def said = one\nend\n"
LOUD = "module HookLoud\n  def one = :odd\nend\n"
HOOK = ->(inside) { "#{LOUD}HOOK_RUNS = []\nActiveSupport.on_load(:action_controller) do\n  HOOK_RUNS << self\n#{inside}\nend\n" }
MODEL = ->(inside) { "Rails.application.config.to_prepare do\n  ActiveSupport.on_load(:action_controller) do\n    HOOK_RUNS << self\n#{inside}\n  end\nend\n" }
AT = ->(inside) { "#{LOUD}HOOK_RUNS = []\n#{MODEL.(inside)}" }
FORMS = {
  "right, nothing" => [AT.("  class HookBox; end"), "1"],
  "right, an own class beside" => [AT.("  class HookBox\n    prepend HookLoud\n  end"), "1"],
  "at the first run" => [AT.("  class HookNote\n    prepend HookLoud\n  end"), ":odd"],
  "a modifier in the body" => [AT.("  class HookNote\n    prepend HookLoud if HOOK_RUNS.size > 4\n  end"), ":odd"],
  "an if in the body" => [AT.("  class HookNote\n    if HOOK_RUNS.size > 4\n      prepend HookLoud\n    end\n  end"), ":odd"],
  "an and in the body" => [AT.("  class HookNote\n    HOOK_RUNS.size > 4 && prepend(HookLoud)\n  end"), ":odd"],
  "a block in the body" => [AT.("  class HookNote\n    HOOK_RUNS.drop(4).each { prepend HookLoud }\n  end"), ":odd"],
  "a def after a modifier" => [AT.("  class HookNote\n    def one = :odd if HOOK_RUNS.size > 4\n  end"), ":odd"],
  "a nested class after a test" => [AT.("  class HookNote\n    if HOOK_RUNS.size > 4\n      class ::HookNote\n        prepend HookLoud\n      end\n    end\n  end"), ":odd"],
  "a method that the body calls" => [AT.("  class HookNote\n    def self.put = HOOK_RUNS.size > 4 ? prepend(HookLoud) : nil\n    put\n  end"), ":odd"],
  "a constant that the first run sets" => [AT.("  class HookNote\n    HOOK_FIRST = HOOK_RUNS.size > 4 ? HookLoud : Comparable\n    prepend HOOK_FIRST\n  end"), ":odd"],
  "a rescue in the body" => [AT.("  class HookNote\n    raise \"a\" if HOOK_RUNS.size < 4\n    prepend HookLoud\n  rescue StandardError\n    nil\n  end"), ":odd"],
  "a loader's class, the second parameter" => ["#{LOUD}Rails.autoloaders.main.on_load(\"HookNote\") { |note, path| note.prepend HookLoud }\n", ":odd"],
  "a loader's class, a class in it" => ["#{LOUD}Rails.autoloaders.main.on_load(\"HookNote\") { |note| note.itself.prepend HookLoud }\n", ":odd"],
  "a loader's class, given on" => ["#{LOUD}Rails.autoloaders.main.on_load(\"HookNote\") { |note| HookLoud.send(:prepend_features, note) }\n", ":odd"],
  "a loader's class, in a list" => ["#{LOUD}Rails.autoloaders.main.on_load(\"HookNote\") { |note| [note].first.prepend(HookLoud) }\n", ":odd"],
  "a loader's module, given on" => ["Rails.autoloaders.main.on_load(\"HookMod\") { |mod| HookNote.prepend(mod) }\nRails.application.config.to_prepare { HookMod }\n", ":odd", "module HookMod\n  def one = :odd\nend\n"],
  "library's class: right, an own class beside" => [HOOK.("  class HookBox\n    prepend HookLoud\n  end"), "2"],
  "library's class: at the first run" => [HOOK.("  class Array\n    prepend HookLoud\n  end"), ":odd"],
  "library's class: a modifier in the body" => [HOOK.("  class Array\n    prepend HookLoud if HOOK_RUNS.size > 4\n  end"), ":odd"],
  "library's class: an if in the body" => [HOOK.("  class Array\n    if HOOK_RUNS.size > 4\n      prepend HookLoud\n    end\n  end"), ":odd"],
  "library's class: an and in the body" => [HOOK.("  class Array\n    HOOK_RUNS.size > 4 && prepend(HookLoud)\n  end"), ":odd"],
  "library's class: a block in the body" => [HOOK.("  class Array\n    HOOK_RUNS.drop(4).each { prepend HookLoud }\n  end"), ":odd"],
  "library's class: a def after a modifier" => [HOOK.("  class Array\n    def count(*) = :odd if HOOK_RUNS.size > 4\n  end"), ":odd"],
  "library's class: a method that the body calls" => [HOOK.("  class Array\n    def self.put = HOOK_RUNS.size > 4 ? prepend(HookLoud) : nil\n    put\n  end"), ":odd"],
  "library's class: a constant that the first run sets" => [HOOK.("  class Array\n    prepend(HOOK_RUNS.size > 4 ? HookLoud : Comparable)\n  end"), ":odd"],
  "library's class: a rescue in the body" => [HOOK.("  class Array\n    raise \"a\" if HOOK_RUNS.size < 4\n    prepend HookLoud\n  rescue StandardError\n    nil\n  end"), ":odd"],
  "library's class: a name that means another class later" => [HOOK.("  HookPick = HOOK_RUNS.size > 4 ? Array : Class.new\n  class HookPick\n    prepend HookLoud\n  end"), ":odd"],
  "library's class: self's own constant" => [HOOK.("  class HookBox\n    HOOK_RUNS.last.prepend(HookLoud) if HOOK_RUNS.size > 4\n  end"), "2"]
}.freeze
name = ENV["ONLY"] || FORMS.keys.first
code, gives, model = FORMS.fetch(name)
if name.start_with?("library")
  code = code.sub("def one", "def count(*)")
  note = "class HookNote\n  def said = [1, 2].count\nend\n"
end
SHOP = { "write" => { "config/initializers/hook_note.rb" => code, "app/models/hook_note.rb" => note || NOTE }.merge(model ? { "app/models/hook_mod.rb" => model } : {}) }.freeze
CASES = [[name, nil, gives, "HookNote#said"]].freeze
puts FORMS.keys if ENV["NAMES"]
