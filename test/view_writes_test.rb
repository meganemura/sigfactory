# frozen_string_literal: true

require "test_helper"
require "sigfactory/view_writes"

# ViewWrites says where a text may give a controller another view than the
# one its `helpers` gave when the app booted.
class ViewWritesTest < Minitest::Test
  def place(text) = Sigfactory::ViewWrites.place({ "app/a.rb" => text })

  def test_what_a_controller_and_a_spec_write_changes_nothing
    ["class Cards < Base\n  helper Loud\n  helper_method :badge\n  self.helper(:all)\nend", "RSpec.describe Loud, type: :helper do\nend", "helpers.badge", "Cards.helpers.badge",
     "page.send(:helpers)", "# view_context.helper"].each { |text| assert_nil place(text), text }
  end

  def test_what_may_give_another_view
    ["Cards.helper(Loud)", "Cards&.helper(Loud)", "Cards.send(:helper, Loud)", "Cards.public_send(\"hel\" \"per\", Loud)", "Cards.method(:helper).call(Loud)", "Cards._helpers, other = Loud, 1",
     "Cards.send(\"_hel\" \"pers=\", Loud)", "Cards.clear_helpers", "def view_context_class = Loud", "@_helper_proxy = 7", "Cards.instance_variable_set(\"@helper\" \"_proxy\", 7)",
     "Cards.send(\"_h\\x65lpers=\", Loud)"].each { |text| assert place(text), text }
  end
end
