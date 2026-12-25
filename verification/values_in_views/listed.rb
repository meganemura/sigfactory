# frozen_string_literal: true

# A page with `render @books` that a class above the writer of @books runs. The partial of a line reads @item, which only `show`
# guards. Each form lets the class above hold lines in @books in another way, so the page renders the partial with no @item.
# "right" gives it none. "WRONG" is a line's page whose @item has no nil.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby listed.rb CHECKOUT FORM...
checkout, *names = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"

# above: the class above, below: what the writer adds, files: other files.
ABOVE = {
  "right" => ["", ""],
  "written" => ["  before_action { @books = Customer.all }\n", ""],
  "by_name" => ["  before_action { instance_variable_set(:@books, Customer.all) }\n", ""],
  "by_computed_name" => ["  before_action { instance_variable_set(\"@\#{params[:list]}\", Customer.all) }\n", ""],
  "by_writer" => ["  attr_writer :books\n  before_action { self.books = Customer.all }\n", ""],
  "by_writer_sent" => ["  attr_writer :books\n  before_action { public_send(:books=, Customer.all) }\n", ""],
  "from_outside" => ["  before_action Filler\n", "", { "app/models/filler.rb" => "class Filler\n  def self.before(controller) = controller.instance_variable_set(:@books, Customer.all)\nend\n" }],
  "from_outside_by_name" => ["  before_action Filler\n", "", { "app/models/filler.rb" => "class Filler\n  def self.before(controller) = { books: Customer.all }.each { |name, value| controller.instance_variable_set(\"@\#{name}\", value) }\nend\n" }],
  "by_concern" => ["  include Filled\n", "", { "app/controllers/concerns/filled.rb" => "module Filled\n  extend ActiveSupport::Concern\n  included { before_action :fill }\n  def fill = @books = Customer.all\nend\n" }],
  "by_multiple" => ["  before_action { @books, @one = Customer.all, 1 }\n", ""],
  "by_or" => ["  before_action { @books ||= Customer.all }\n", ""],
  "by_locals" => ["  def index = render(locals: { one: 1 }, assigns: { books: Customer.all })\n", ""],
  "by_view_assigns" => ["  def view_assigns = super.merge(\"books\" => Customer.all)\n", ""],
  "by_helper" => ["  helper_method :books\n  def books = (view_context_class; @books = Customer.all)\n", ""]
}.freeze
forms = ABOVE.slice(*names)
root = Dir.mktmpdir
Shop.copy(root, database: true)
File.write("#{root}/#{Sigfactory::Init::CONFIG}", "\nSigfactory.infer_types = true\nSigfactory.check_templates = true\n", mode: "a")
app = File.read("#{root}/config/application.rb")
File.write("#{root}/config/application.rb", app.sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
write = ->(path, text) { FileUtils.mkdir_p(File.dirname("#{root}/#{path}")) && File.write("#{root}/#{path}", text) }
routes = +""
forms.each do |name, (above, below, files)|
  word = name.delete("_")
  camel = word.capitalize
  text = ->(one) { one.gsub(/@books\b/, "@books_#{word}").gsub(/\bbooks\b/, "books_#{word}").gsub(/\b(Filler|Filled)\b/) { "#{$1}#{word}" } }
  write.("app/controllers/shelf#{word}_controller.rb", text.("class Shelf#{word}Controller < ActionController::Base\n  def index; end unless method_defined?(:index)\n#{above}end\n").sub("  def index; end unless method_defined?(:index)\n", above.include?("def index") ? "" : "  def index; end\n"))
  write.("app/controllers/row#{word}_controller.rb", text.("class Row#{word}Controller < Shelf#{word}Controller\n  before_action :set_item, only: :show\n  def index = @books = Coupon.all\n  def show; end\n#{below}  private\n  def set_item\n    @item = Customer.find_by(email: params[:id])\n    head(:not_found) unless @item\n  end\nend\n"))
  files&.each { |path, one| write.(path.sub(/(filler|filled)/) { "#{$1}#{word}" }, text.(one)) }
  write.("app/views/shelf#{word}/index.html.erb", text.("<%= render @books %>\n"))
  write.("app/views/row#{word}/show.html.erb", "<%= render \"customers/customer\" %>\n")
  routes << "  get \"/shelf#{word}\" => \"shelf#{word}#index\"\n  get \"/row#{word}/list\" => \"row#{word}#index\"\n  get \"/row#{word}\" => \"row#{word}#show\"\n"
end
write.("app/views/customers/_customer.html.erb", "<%= item_given(@item) %>\n")
write.("app/views/coupons/_coupon.html.erb", "one\n")
write.("app/helpers/given_helper.rb", "module GivenHelper\n  def item_given(one) = one.to_s\nend\n")
write.("config/routes.rb", "Rails.application.routes.draw do\n#{routes}end\n")
status, out, err = Shop.sigfactory(root, "rbs")
abort "#{names.join(" ")}: #{out}#{err}"[0, 700] unless status == 0
rows = JSON.parse(File.read("#{root}/.sigfactory/results.json"))
given = rows["parameters"].find { _1["method"] == "item_given" }
type = given && (given["type"] || "untyped (#{given["reason"]})")
puts "#{type.to_s.match?(/nil|untyped/) || names == ["right"] ? "ok   " : "WRONG"} #{names.join(" ")}: #{type.inspect}"
FileUtils.rm_rf(root)
