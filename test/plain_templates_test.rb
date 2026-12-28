# frozen_string_literal: true

# What Reflect::PlainTemplates reads in one Ruby text of the app: whether it
# may move a lookup or write the view's buffer by a name it computes. The
# booted contract tests check that the answer closes the gates.
require "test_helper"
require "ripper"
require "sigfactory/reflect"

class PlainTemplatesTest < Minitest::Test
  # Each runs a write whose name the text does not give.
  COMPUTED = [
    'send(:instance_variable_set, "@#{n}_buffer", v)', 'public_send("instance_variable_set", "@#{n}", v)',
    'method(:instance_variable_set).call("@#{n}_buffer", v)', "xs.each(&:send)", "%i[send]", "alias write instance_variable_set",
    'assign({ "#{n}_buffer" => v })', 'assign("#{n}_buffer" => v)', "assign n => v", "assign(h)", "assign(**h)", "assign(*h)",
    "assign(n, v)", "self.assign h", "view&.assign(h)", "view.assign({ a: 1, **h })", "public_send(:assign, h)",
    "render(assigns: h)", "render(:assigns => h)", 'render("assigns" => h)', "def view_assigns = {}", "def self.view_assigns = {}", "define_method(:view_assigns) { h }", "alias view_assigns other"
  ].freeze
  # Each spells every name it writes, or writes none.
  SPELLED = [
    "assign(:user, u)", 'assign("user", u)', "assign(user: u)", 'assign({ user: u, "b" => 1, :c => 2 })', "assign({})", "assign()",
    "assign = 1; assign", "assigns(:story)", 'controller.view_assigns["story"]', 'link_to("x", method: :delete)', 'params["method"]', "send(:foo, 1)", "try(:foo)"
  ].freeze

  def test_a_computed_write_of_a_view_variable_closes_the_gate
    assert_equal COMPUTED, COMPUTED.select { moved?(_1) }
    assert_equal [], SPELLED.select { moved?(_1) }
  end

  def test_interpolated_send_can_only_reach_matching_names
    moves = ->(text) { Sigfactory::Reflect::PlainTemplates.lookup_moved?(Ripper.sexp(text), ["view_paths="]) }
    ['send("#{n}_label=", v)', 'public_send(:"label_#{n}", v)'].each { refute moves.call(_1) }
    ['send("#{n}_paths=", v)', 'public_send("view_#{n}", v)', 'send("#{n}", v)',
     'send("s#{n}", :view_paths=, v)', 'send("#{n}\x3d", v)'].each { assert moves.call(_1) }
  end

  private

  def moved?(text) = Sigfactory::Reflect::PlainTemplates.lookup_moved?(Ripper.sexp(text), [])
end
