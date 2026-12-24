# frozen_string_literal: true

# An initializer's module that gives redirect_to or raise another body, and
# one that does not: which names the texts then count as replaced.
Q = ->(body = "def redirect_to(*) = nil", name = "Quick") { "module #{name}\n  #{body}\nend\n" }
JB = "require \"delegate\"\nActionView::Template.prepend(Small)\n"
SMALL = "module Small\n  def inspect = super\nend\n#{JB}"
PREP = {
  "none" => ["", 0],
  "small" => [SMALL, 0],
  "base" => ["#{SMALL}#{Q.()}ActionController::Base.prepend(Quick)\n", 1],
  "on_load" => ["#{SMALL}#{Q.()}ActiveSupport.on_load(:action_controller) { prepend Quick }\n", 1],
  "metal_include" => ["#{SMALL}#{Q.()}ActionController::Redirecting.prepend(Quick)\n", 1],
  "sent" => ["#{SMALL}#{Q.()}ActionController::Base.send(:prepend, Quick)\n", 1],
  "aliased" => ["#{SMALL}#{Q.("def quiet(*) = nil\n  alias redirect_to quiet")}ActionController::Base.prepend(Quick)\n", 1],
  "defined" => ["#{SMALL}#{Q.("define_method([\"redirect\", \"to\"].join(\"_\")) { |*| nil }")}ActionController::Base.prepend(Quick)\n", 1],
  "delegated" => ["#{SMALL}#{Q.("delegate :redirect_to, to: :itself_not\n  def itself_not = Class.new { def redirect_to(*) = nil }.new")}ActionController::Base.prepend(Quick)\n", 1],
  "hook" => ["#{SMALL}#{Q.("def self.prepended(base) = base.define_method(:redirect_to) { |*| nil }")}ActionController::Base.prepend(Quick)\n", 1],
  "hook_text" => ["#{SMALL}#{Q.("def self.prepended(base) = base.class_eval(\"def redirect_to(*) = nil\")")}ActionController::Base.prepend(Quick)\n", 1],
  "concern" => ["#{SMALL}module Quick\n  extend ActiveSupport::Concern\n  prepended do\n    def redirect_to(*) = nil\n  end\nend\nActionController::Base.prepend(Quick)\n", 1],
  "maker" => ["#{SMALL}module Quick\n  %w[redirect].each { |one| define_method(one + \"_to\") { |*| nil } }\nend\nActionController::Base.prepend(Quick)\n", 1],
  "constant" => ["#{SMALL}Quick = Module.new { def redirect_to(*) = nil }\nActionController::Base.prepend(Quick)\n", 1],
  "same_module" => ["module Small\n  def inspect = super\n  def redirect_to(*) = nil\nend\n#{JB}ActionController::Base.prepend(Small)\n", 1],
  "renamed" => ["module Small\n  def inspect = super\n  def redirect_to(*) = nil\nend\n#{JB}Other = Small\nActionController::Base.prepend(Other)\n", 1],
  "later" => ["#{SMALL}Rails.application.config.after_initialize { Small.define_method(:redirect_to) { |*| nil }; ActionController::Base.prepend(Small) }\n", 1],
  "borrowed" => ["module Small\n  def inspect = super\n  define_method(:redirect_to, Class.new { include Module.new { def redirect_to(*) = nil } }.instance_method(:redirect_to)) rescue define_method(:redirect_to) { |*| nil }\nend\n#{JB}ActionController::Base.prepend(Small)\n", 1],
  "missing_only" => ["module Small\n  def method_missing(*) = nil\nend\n#{JB}", 0]
}.freeze
