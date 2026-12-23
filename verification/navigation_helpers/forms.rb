# Writes one shop a form for `link_to` and `button_to`, each beside a control: ruby forms.rb DIR
# Rails 8.2 defines both in ActionView::Helpers::NavigationHelper, and its button_to ends with form_tag.
require "fileutils"
HELPER = "module MoneyHelper\n  def pay = link_to(\"a\", \"/b\")\n  def go = button_to(\"a\", \"/b\")\n  def fw = form_with(url: \"/b\") { \"x\" }\n  def two = 2\nend\n"
KIT = "class TagKit\n  def content_tag_string(*) = 7\n  def link_to(*) = 7\n  def button_to(*) = 7\n  def form_tag(*) = 7\nend\n"
CONTROLLER = "class ApplicationController < ActionController::Base\nend\n"
VIEW = "ApplicationController.new.tap { |one| one.request = ActionDispatch::TestRequest.create }.view_context"
@dir = ARGV.fetch(0)
FileUtils.mkdir_p(@dir)
def form(name, files = {}, on: VIEW)
  shop = { "app/models/tag_kit.rb" => KIT, "app/helpers/money_helper.rb" => HELPER, "app/controllers/application_controller.rb" => CONTROLLER }.merge(files)
  File.write("#{@dir}/#{name}_shop_cases.rb", <<~RUBY)
    SHOP = { "write" => #{shop.inspect} }.freeze
    RUN = "[:pay, :go, :fw].map { |way| [way, (#{on}.public_send(way) rescue $!.class)] }"
    CASES = [["#{name} pay", nil, ":odd", "MoneyHelper#pay"], ["#{name} go", nil, ":odd", "MoneyHelper#go"], ["#{name} fw", nil, ":odd", "MoneyHelper#fw"], ["#{name} two", nil, "2", "MoneyHelper#two"]].freeze
  RUBY
end
other = ->(text) { { "app/helpers/other_helper.rb" => "module OtherHelper\n  #{text}\nend\n" } }
card = ->(text) { { "app/models/card.rb" => "class Card\n  include MoneyHelper\n  #{text}\nend\n" } }
starts = ->(text) { { "config/initializers/odd.rb" => "#{text}\n" } }
URL = "ActionView::Helpers::UrlHelper"
NAV = "ActionView::Helpers::NavigationHelper"
nav = "(defined?(#{NAV}) ? #{NAV} : #{URL})"
form("control")
form("card_def", card["def link_to(*) = 7\n  def button_to(*) = 7"], on: "Card.new")
form("card_delegate", card["delegate :link_to, :button_to, to: :kit\n  def kit = TagKit.new"], on: "Card.new")
form("card_struct", { "app/models/card.rb" => "Card = Struct.new(:link_to, :button_to) do\n  include MoneyHelper\nend\n" }, on: "Card.new(7, 7)")
form("card_delegator", { "app/models/card.rb" => "class Card < SimpleDelegator\n  include MoneyHelper\nend\n" }, on: "Card.new(TagKit.new)")
form("card_content", card["include ActionView::Helpers\n  def content_tag(*) = 7"], on: "Card.new")
form("card_builder", card["include ActionView::Helpers\n  def tag_builder = TagKit.new"], on: "Card.new")
form("card_form", card["include #{URL}\n  def form_tag(*) = 7"], on: "Card.new")
form("card_nav", card["include #{nav}\n  def form_tag(*) = 7\n  def content_tag(*) = 7"], on: "Card.new")
form("other_form_tag", other["def form_tag(*) = 7"])
form("other_body", other["def form_tag_with_body(*) = 7"])
form("other_html", other["def form_tag_html(*) = 7"])
form("other_prevent", other["def prevent_content_exfiltration(*) = 7"])
form("other_capture", other["def capture(*) = 7"])
form("other_join", other["def safe_join(*) = 7"])
form("other_super", other["def link_to(*) = super && nil\n  def button_to(*) = super && nil"])
form("other_alias", other["def self.included(base) = base.alias_method(:link_to, :two_words)\n  def two_words(*) = 7"])
form("helper_method", { "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper_method :link_to, :button_to, :form_tag\n  def link_to(*) = 7\n  def button_to(*) = 7\n  def form_tag(*) = 7\nend\n" })
words = "Module.new do\n  def link_to(*) = 7\n  def button_to(*) = 7\nend"
form("url_prepend", starts["#{URL}.prepend(#{words})"])
form("nav_prepend", starts["#{nav}.prepend(#{words})"])
form("url_open", starts["module ActionView::Helpers::UrlHelper\n  def link_to(*) = 7\n  def button_to(*) = 7\nend"])
form("helpers_include", starts["ActionView::Helpers.include(#{words})"])
form("base_prepend", starts["ActiveSupport.on_load(:action_view) { prepend(#{words}) }"])
late = ->(on) { card["def self.flip\n    #{on}.define_method(:link_to) { |*| 7 }\n    #{on}.define_method(:button_to) { |*| 7 }\n    #{VIEW}\n  end"] }
form("late_url", late[URL], on: "Card.flip")
form("late_nav", late["ActionView::Helpers::NavigationHelper"], on: "Card.flip")
form("late_base", late["ActionView::Base"], on: "Card.flip")
form("late_form_tag", card["def self.flip\n    ActionView::Helpers::FormTagHelper.define_method(:form_tag) { |*| 7 }\n    #{VIEW}\n  end"], on: "Card.flip")
form("extended", card["def self.flip = #{VIEW}.extend(OtherHelper)"].merge("app/models/other_helper.rb" => "module OtherHelper\n  def form_tag(*) = 7\n  def link_to(*) = 7\nend\n"), on: "Card.flip")
form("one_object", card["def self.flip\n    view = #{VIEW}\n    def view.form_tag(*) = 7\n    def view.link_to(*) = 7\n    view\n  end"], on: "Card.flip")
form("made_class", { "app/models/card.rb" => "class Card\n  def self.flip\n    Class.new(ActionView::Base) do\n      include MoneyHelper\n      def form_tag(*) = 7\n      def link_to(*) = 7\n    end.empty\n  end\nend\n" }, on: "Card.flip")
form("nil_name", { "app/helpers/money_helper.rb" => HELPER.sub('link_to("a", "/b")', "link_to(nil, nil)").sub('button_to("a", "/b")', 'button_to(nil, nil) { nil }') })
