class HelperUses
  def self.money = ApplicationController.helpers.number_to_currency(5)
  def self.words = ApplicationController.helpers.time_ago_in_words(Time.now)
  def self.strip = ApplicationController.helpers.strip_tags("<a>b</a>")
  def self.clean = ApplicationController.helpers.sanitize("<a>b</a>", tags: %w[a])
  def self.link = ApplicationController.helpers.link_to("a", "/b", class: "c")
  def self.block_link = ApplicationController.helpers.link_to("/b") { "a" }
  def self.image = ApplicationController.helpers.image_tag("http://a.b/c.png", alt: "a")
  def self.content = ApplicationController.helpers.content_tag(:div, "a", class: "b")
  def self.tag = ApplicationController.helpers.tag.div("a", id: 1)
  def self.many = ApplicationController.helpers.pluralize(2, "card")
  def self.id_of = ApplicationController.helpers.dom_id(Customer.new)
  def self.cut = ApplicationController.helpers.truncate("abc", length: 2)
  def self.join = ApplicationController.helpers.safe_join(%w[a b], ", ")
  def self.raw = ApplicationController.helpers.raw("a")
  def self.translated = ApplicationController.helpers.t("hello", default: "a")
  def self.local = ApplicationController.helpers.l(Date.today)
  def self.asset = ApplicationController.helpers.asset_path("http://a.b/c.png")
  def self.simple = ApplicationController.helpers.simple_format("a\nb")
  def self.capture = ApplicationController.helpers.capture { "a" }
  def self.size = ApplicationController.helpers.number_to_human_size(1024)
  def self.asked = ApplicationController.helpers.respond_to?(:badge)
  def self.send_it = ApplicationController.helpers.public_send(:number_with_delimiter, 1000)
  def self.controller = ApplicationController.helpers.controller
  def self.request = ApplicationController.helpers.request
  def self.view = ApplicationController.helpers.is_a?(ActionView::Base)
  def self.same = ApplicationController.helpers.equal?(ApplicationController.helpers)
  def self.base = ActionController::Base.helpers.number_to_currency(5)
  def self.html = CardsController.helpers.render(inline: "<%= @card.inspect %>")
  def self.shown = CardsController.helpers.render(template: "cards/show")
  delegate :number_to_currency, :strip_tags, to: "ApplicationController.helpers"
  def helpers = ApplicationController.helpers
  def own = helpers.number_to_currency(5)
end
