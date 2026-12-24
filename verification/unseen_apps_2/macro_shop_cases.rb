# frozen_string_literal: true

# One booted shop a form (ONLY). A concern's macro makes methods that send the
# names it is given, and MacroCrate gets the macro in a way that only the
# texts, only the boot, or only a run shows. The name comes in two parts, so no
# text spells it: `{ k: 1 }` reaches the private MacroCrate#fill.
PRICED = "module MacroPriced\n  extend ActiveSupport::Concern\n  class_methods do\n    def priced(*fields)\n      fields.each { |field| define_method(\"\#{field}_x\") { |**all| self.send(field, **all) } }\n    end\n  end\nend\n"
BOX = "class MacroBox\n  include MacroPriced\n  priced :size\n  def size = 1\nend\n"
CRATE = ->(more = "") { "class MacroCrate\n#{more}  def self.kept = new.run\n  def run = fill(\"a\")\n\n  private\n\n  def fill(item) = item.to_s\nend\n" }
NAME = ":\"fi\#{:ll}\""
late = ->(code) { "class MacroLate\n  def go\n    #{code}\n  end\nend\n" }
FORMS = {
  "right" => {},
  "included" => { "macro_crate" => CRATE.("  include MacroPriced\n  priced #{NAME}\n") },
  "prepended" => { "macro_crate" => CRATE.("  prepend MacroPriced\n  singleton_class.include(MacroPriced::ClassMethods)\n  priced #{NAME}\n") },
  "through_a_concern" => { "macro_both" => "module MacroBoth\n  extend ActiveSupport::Concern\n  include MacroPriced\n  included { priced #{NAME} }\nend\n", "macro_crate" => CRATE.("  include MacroBoth\n") },
  "in_its_own_included" => { "macro_priced" => PRICED.sub("Concern\n", "Concern\n  included { priced(*names) if respond_to?(:names) }\n"), "macro_crate" => CRATE.("  def self.names = [#{NAME}]\n  include MacroPriced\n") },
  "singleton_body" => { "macro_crate" => CRATE.("  class << self\n    include MacroPriced::ClassMethods\n  end\n  priced #{NAME}\n") },
  "loaded_subclass" => { "test/models/macro_low_test.rb" => "require \"test_helper\"\nclass MacroLow < MacroCrate\n  include MacroPriced\n  priced #{NAME}\nend\n" },
  "lib_subclass" => { "lib/macro_low.rb" => "class MacroLow < MacroCrate\n  include MacroPriced\n  priced #{NAME}\nend\n" },
  "initializer" => { "config/initializers/macro.rb" => "Rails.application.config.to_prepare do\n  MacroCrate.include(MacroPriced)\n  MacroCrate.priced(#{NAME})\nend\n" },
  "late_class_new" => { "macro_late" => late.("Class.new(MacroCrate) do\n      include MacroPriced\n      priced #{NAME}\n    end") },
  "late_dup" => { "macro_late" => late.("low = MacroCrate.dup\n    low.include(MacroPriced)\n    low.priced(#{NAME})\n    low") },
  "late_singleton" => { "macro_late" => late.("crate = MacroCrate.new\n    crate.singleton_class.include(MacroPriced)\n    crate.singleton_class.priced(#{NAME})\n    crate") },
  "late_singleton_body" => { "macro_late" => late.("crate = MacroCrate.new\n    class << crate\n      include MacroPriced\n      priced #{NAME}\n    end\n    crate") },
  "late_class_eval" => { "macro_late" => late.("MacroCrate.class_eval do\n      include MacroPriced\n      priced #{NAME}\n    end") },
  "late_class_eval_text" => { "macro_late" => late.("MacroCrate.class_eval(\"include MacroPriced; priced #{NAME.gsub('"', '\\"').gsub('#', '\\#')}\")") },
  "late_list" => { "macro_late" => late.("[MacroCrate].each { |one| one.include(MacroPriced) }\n    MacroCrate.priced(#{NAME})") },
  "late_named" => { "macro_late" => late.("\"MacroCrate\".constantize.include(\"MacroPriced\".constantize)\n    MacroCrate.priced(#{NAME})") },
  "late_included_modules" => { "macro_late" => late.("MacroCrate.include(MacroBox.included_modules.first)\n    MacroCrate.priced(#{NAME})") },
  "late_send" => { "macro_late" => late.("MacroCrate.send(:include, MacroPriced)\n    MacroCrate.priced(#{NAME})") },
  "late_bound" => { "macro_late" => late.("MacroBox.method(:priced).unbind.bind_call(MacroCrate, #{NAME})") },
  "late_append" => { "macro_late" => late.("MacroPriced.append_features(MacroCrate)\n    MacroCrate.priced(#{NAME})") },
  "late_constant" => { "macro_late" => "class MacroLate\n  MIX = MacroPriced\n  def go\n    MacroCrate.include(MIX)\n    MacroCrate.priced(#{NAME})\n  end\nend\n" },
  "on_load" => { "macro_crate" => "class MacroCrate < ApplicationRecord\n  self.table_name = \"products\"\n  def self.kept = new.run\n  def run = fill(\"a\")\n\n  private\n\n  def fill(item) = item.to_s\nend\n",
                 "config/initializers/macro.rb" => "Rails.application.config.to_prepare { ActiveRecord::Base.include(MacroPriced) }\n", "macro_late" => late.("MacroCrate.priced(#{NAME})") }
}.freeze
form = ENV.fetch("ONLY")
files = { "macro_priced" => PRICED, "macro_box" => BOX, "macro_crate" => CRATE.() }.merge(FORMS.fetch(form))
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => files.to_h { |path, text| [path.include?("/") ? path : "app/models/#{path}.rb", text] } }.freeze
CASES = [[form, nil, form == "right" ? "\"a\"" : "{ k: 1 }", "MacroCrate#fill(item)"]].freeze
