# frozen_string_literal: true

# A module that the block of a load hook puts on a class, in a booted app.
# `:action_controller` runs its blocks once for each kind of controller. A
# class statement in such a block opens the same class each time, and self
# is another one each time. In the form of bin/probe.
NOTE = ->(at) { "class Hook#{at}Note\n  def one = 1\n  def said = one\nend\n" }
# name => [the code of the initializer, what `said` gives]. HookN is the
# form's own prefix.
FORMS = {
  "a class of the initializer" => ["class HookNBox; end\nActiveSupport.on_load(:action_controller) do\n  class HookNBox\n    prepend HookNLoud\n  end\nend", "1"],
  "a class in a module" => ["module HookNShop; class Box; end; end\nActiveSupport.on_load(:action_controller) do\n  module HookNShop\n    class Box\n      prepend HookNLoud\n    end\n  end\nend", "1"],
  "the class itself" => ["Rails.application.config.to_prepare do\n  ActiveSupport.on_load(:action_controller) do\n    class HookNNote\n      prepend HookNLoud\n    end\n  end\nend", ":odd"],
  "the class by its constant" => ["Rails.application.config.to_prepare do\n  ActiveSupport.on_load(:action_controller) { HookNNote.prepend HookNLoud }\nend", ":odd"],
  "a hook that runs after the boot" => ["ActiveSupport.on_load(:hook_n) do\n  class HookNNote\n    prepend HookNLoud\n  end\nend", ":odd"],
  "a hook of a computed name" => ["ActiveSupport.on_load([:hook_n].first) do\n  class HookNNote\n    prepend HookNLoud\n  end\nend", ":odd"],
  "a hook that the block may leave" => ["HOOK_N_GATE = []\nActiveSupport.on_load(:action_controller) do\n  next if HOOK_N_GATE.empty?\n\n  class HookNNote\n    prepend HookNLoud\n  end\nend", ":odd"],
  "a hook that asks first" => ["HOOK_N_GATE = []\nActiveSupport.on_load(:action_controller) do\n  if HOOK_N_GATE.any?\n    class HookNNote\n      prepend HookNLoud\n    end\n  end\nend", ":odd"],
  "a def in the hook" => ["ActiveSupport.on_load(:action_controller) do\n  class HookNBox\n    def self.put(on) = on.prepend(HookNLoud)\n  end\nend", ":odd"],
  "a class under self" => ["class HookNBox; end\nActiveSupport.on_load(:action_controller) do\n  class self::HookNPart < HookNBox\n    prepend HookNLoud\n  end\nend", "1"],
  "a hook that hands self on" => ["module HookNTake\n  def self.included(on) = on.include(HookNLoud)\nend\nActiveSupport.on_load(:action_controller) { include HookNTake }", "1"],
  "a hook on one class" => ["class HookNBox; end\nActiveSupport.on_load(:action_controller_base) do\n  class HookNBox\n    prepend HookNLoud\n  end\nend", "1"]
}.freeze
ONLY = ENV["ONLY"] && Regexp.new(ENV["ONLY"])
KEPT = FORMS.each_with_index.filter_map { |(name, form), at| [name, ("a".ord + at).chr, form] if ONLY.nil? || name.match?(ONLY) }
FILES = KEPT.map do |_, at, (code, _)|
  code = code.gsub("HookN", "Hook#{at.upcase}").gsub("HOOK_N", "HOOK_#{at.upcase}").gsub("hook_n", "hook_#{at}")
  { "config/initializers/hook_#{at}.rb" => "module Hook#{at.upcase}Loud\n  def one = :odd\nend\n#{code}\n", "app/models/hook_#{at}_note.rb" => NOTE.(at.upcase) }
end.reduce({}, :merge).freeze
SHOP = { "write" => FILES }.freeze
CASES = KEPT.map { |name, at, form| [name, nil, form[1], "Hook#{at.upcase}Note#said"] }.freeze
