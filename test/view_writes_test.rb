# frozen_string_literal: true

require "test_helper"
require "sigfactory/closed_world"
require "sigfactory/rails/view_writes"

# ViewWrites says where a text may give a controller another view than the
# one its `helpers` gave when the app booted.
class ViewWritesTest < Minitest::Test
  # Every statement of an included block of Shown ran as the app booted.
  def place(text, ran: Set["app/a.rb"], hooks: {})
    hosted = Sigfactory::ClosedWorld.hosted({ "app/a.rb" => text }, []).select { |_, host| host&.first == "Shown" }.keys.to_set
    Sigfactory::ViewWrites.place({ "app/a.rb" => text }, ran:, hosted:, hooks:)
  end

  def test_what_a_controller_and_a_spec_write_changes_nothing
    ["class Cards < Base\n  helper Loud\n  helper_method :badge\n  self.helper(:all)\nend", "RSpec.describe Loud, type: :helper do\nend", "helpers.badge", "Cards.helpers.badge",
     "page.send(:helpers)", "helper.badge", "module Shown\n  included do\n    helper Loud\n    helper_method :badge\n  end\nend", "# view_context.helper"].each { |text| assert_nil place(text), text }
  end

  # helper, helper_method, and helper_attr write to the module of the view.
  # Only a statement that the boot ran is in the facts.
  def test_a_macro_that_the_boot_did_not_run_counts
    ["def self.louder = helper(Loud)", "def self.louder = helper { def badge = 5 }", "def self.louder = helper_method(:badge)", "def self.louder = helper_attr(:badge)",
     "def self.louder = self.helper(Loud)", "def show = self.class.instance_exec { helper Loud }", "helper Loud if late?", "class << self\n    alias louder helper\n  end", "delegate :helper_method, to: :class",
     "LATE = :helper_method", "[:helper].each { |name| send(name, Loud) }"].each { |line| assert place("class Cards < Base\n  #{line}\nend"), line }
    ["Cards.class_eval { helper Loud }", "Class.new(Cards) { helper Loud }", "Cards.helper_method(:badge)", "Cards.send(:helper_method, :badge)", "[Loud].each(&Cards.method(:helper))",
     "Cards.then { |one| one.helper(Loud) }", "module Late\n  included do\n    helper Loud\n  end\nend", "module Shown\n  def self.included(base) = base.helper_method(:badge)\nend"].each { |text| assert place(text), text }
    assert place("class Cards\n  helper Loud\nend", ran: Set[])
  end

  # The code of a page holds its words as strings.
  def test_a_page_that_mixes_a_module_in
    ["extend Loud", "self.extend(Loud)", "send(:extend, Loud)", "send('include', Loud)", "class << self; include Loud; end"].each { assert Sigfactory::ViewWrites.mixes?(_1), _1 }
    ["@out.safe_append='Please include your name '.freeze;", "rows.include?(1)", "f.select(:a, [], include_blank: true)", "plain"].each { refute Sigfactory::ViewWrites.mixes?(_1), _1 }
  end

  # A load hook runs its block on the classes the booted app names.
  def test_the_block_of_a_load_hook_ran_where_the_hook_did
    hooks = { "action_mailer" => ["ActionMailer::Base"], "action_controller_base" => ["ActionController::Base"] }
    mailer, controller = %w[action_mailer action_controller_base].map { "ActiveSupport.on_load(:#{_1}) { helper Loud }" }
    assert_nil place(mailer, ran: Set[], hooks:)
    assert_nil place(controller, hooks:)
    assert place(controller, ran: Set[], hooks:)
    [mailer, controller].each { assert place(_1) }
    assert place(mailer.sub("mailer)", "mailer, yield: true)"), hooks:)
    assert place("def go = #{controller}", hooks:)
    assert place(controller.sub("helper Loud", "def self.go = helper(Loud)"), hooks:)
  end

  def test_what_may_give_another_view
    ["Cards.helper(Loud)", "Cards&.helper(Loud)", "Cards.send(:helper, Loud)", "Cards.public_send(\"hel\" \"per\", Loud)", "Cards.method(:helper).call(Loud)", "Cards._helpers, other = Loud, 1",
     "Cards.send(\"_hel\" \"pers=\", Loud)", "Cards.clear_helpers", "def view_context_class = Loud", "@_helper_proxy = 7", "Cards.instance_variable_set(\"@helper\" \"_proxy\", 7)",
     "Cards.send(\"_h\\x65lpers=\", Loud)"].each { |text| assert place(text), text }
  end
end
