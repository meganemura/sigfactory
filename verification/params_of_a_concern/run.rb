# frozen_string_literal: true

# `index` runs a read of `params[:id]`, and no route to `index` gives :id. The controller's own `show` reads the key too, with a route
# that gives it. Each form lets the read of `index` reach the checker in a way of its own, most of them through a concern. All the
# forms share one booted shop. "TYPED" is a wrong type: Rails gives nil there. Forms named `right` must be typed.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby run.rb CHECKOUT [NAME...]
checkout, *only = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"

READ = "@NAME = params[:id]"
# concern: the module's text, inner: the controller's class body, index: the action, files: others. NAME is the form, Name its constant.
Form = Data.define(:concern, :inner, :index, :files, :base, :routes, :head) do
  def initialize(concern: nil, inner: "", index: "find_NAME", files: {}, base: "ActionController::Base", routes: "resources :NAMEs, only: %i[index show]", head: "include HasName") = super
end
FIND = "def find_NAME\n  #{READ}\nend"
IN_MODULE = "module HasName\n  #{FIND.gsub("\n", "\n  ")}\nend\n"
ON_SHOW = "module HasName\n  extend ActiveSupport::Concern\n  included { before_action :set_NAME, only: :show }\n  def set_NAME\n    #{READ}\n  end\nend\n"
TWO = { "app/controllers/concerns/inner_NAME.rb" => "module InnerName\n  extend ActiveSupport::Concern\n  def set_NAME = 1\nend\n" }.freeze
FORMS = {
  "righta" => Form.new(concern: IN_MODULE, routes: "resources :NAMEs, only: :show", index: "1"),
  "rightb" => Form.new(head: "", inner: "def unused = 1", index: "1", routes: "resources :NAMEs, only: :show"),
  "plain" => Form.new(concern: IN_MODULE),
  "ofown" => Form.new(head: "", inner: FIND),
  "nested" => Form.new(concern: "module HasName\n  include InnerName\nend\n", files: { "app/controllers/concerns/inner_NAME.rb" => IN_MODULE.sub("HasName", "InnerName") }),
  "ahead" => Form.new(concern: IN_MODULE, head: "prepend HasName"),
  "above" => Form.new(concern: IN_MODULE, head: "", base: "BaseNameController", files: { "app/controllers/base_NAME_controller.rb" => "class BaseNameController < ActionController::Base\n  include HasName\nend\n" }),
  "inlib" => Form.new(files: { "lib/has_NAME.rb" => IN_MODULE, "config/initializers/NAME.rb" => "require Rails.root.join(\"lib/has_NAME\").to_s\n" }),
  "inlibof" => Form.new(files: { "lib/has_NAME.rb" => IN_MODULE, "config/initializers/NAME.rb" => "Rails.autoloaders.main.push_dir(Rails.root.join(\"lib\").to_s) unless Rails.autoloaders.main.dirs.include?(Rails.root.join(\"lib\").to_s)\n" }),
  "inconfig" => Form.new(files: { "config/initializers/has_NAME.rb" => IN_MODULE }),
  "inbase" => Form.new(head: "", base: "BaseName", files: { "lib/base_NAME.rb" => "class BaseName < ActionController::Base\n  #{FIND}\nend\n", "config/initializers/NAME.rb" => "Rails.autoloaders.main.push_dir(Rails.root.join(\"lib\").to_s)\n" }),
  "includeddef" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included do\n    #{FIND}\n  end\nend\n"),
  "includedcall" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included { before_action { #{READ} } }\nend\n", index: "1"),
  "onconcerning" => Form.new(head: "", inner: "concerning :Finds do\n  #{FIND}\nend"),
  "innermodule" => Form.new(head: "", inner: "module Finds\n  #{FIND}\nend\ninclude Finds"),
  "newmodule" => Form.new(head: "", inner: "include(Module.new { #{FIND} })"),
  "handon" => Form.new(concern: "module HasName\n  def find_NAME = take_NAME(params)\n  def take_NAME(given)\n    @NAME = given[:id]\n  end\nend\n"),
  "handonown" => Form.new(head: "", inner: "def find_NAME = take_NAME(params)\ndef take_NAME(given)\n  @NAME = given[:id]\nend"),
  "bylocal" => Form.new(concern: "module HasName\n  def find_NAME\n    given = params\n    @NAME = given[:id]\n  end\nend\n"),
  "bythen" => Form.new(concern: "module HasName\n  def find_NAME\n    @NAME = params.then { |given| given[:id] }\n  end\nend\n"),
  "byself" => Form.new(concern: "module HasName\n  def find_NAME\n    @NAME = self.params[:id]\n  end\nend\n"),
  "byword" => Form.new(concern: "module HasName\n  def find_NAME\n    @NAME = params[\"id\"]\n  end\nend\n"),
  "bymethod" => Form.new(concern: "module HasName\n  def given_NAME = params\n  def find_NAME\n    @NAME = given_NAME[:id]\n  end\nend\n"),
  "bymethodown" => Form.new(head: "", inner: "def given_NAME = params\ndef find_NAME\n  @NAME = given_NAME[:id]\nend"),
  "byivar" => Form.new(concern: "module HasName\n  def find_NAME\n    @given_NAME = params\n    @NAME = @given_NAME[:id]\n  end\nend\n"),
  "bysafe" => Form.new(concern: "module HasName\n  def find_NAME\n    @NAME = params&.[](:id)\n  end\nend\n"),
  "bykey" => Form.new(concern: "module HasName\n  KEY = :id\n  def find_NAME\n    @NAME = params[KEY]\n  end\nend\n"),
  "bykeygiven" => Form.new(concern: "module HasName\n  def find_NAME = read_NAME(:id)\n  def read_NAME(key)\n    @NAME = params[key]\n  end\nend\n"),
  "toobject" => Form.new(head: "", index: "TakesName.new(params)", files: { "app/models/takes_NAME.rb" => "class TakesName\n  def initialize(given)\n    @NAME = given[:id]\n  end\nend\n" }),
  "tocontroller" => Form.new(head: "", index: "TakesName.new(self).go", files: { "app/models/takes_NAME.rb" => "class TakesName\n  def initialize(one)\n    @one = one\n  end\n  def go\n    @NAME = @one.params[:id]\n  end\nend\n" }),
  "todelegate" => Form.new(head: "", index: "TakesName.new(self).go", files: { "app/models/takes_NAME.rb" => "class TakesName\n  delegate :params, to: :@one\n  def initialize(one)\n    @one = one\n  end\n  def go\n    @NAME = params[:id]\n  end\nend\n" }),
  "tohanded" => Form.new(head: "", index: "TakesName.new(self).go", files: { "app/models/takes_NAME.rb" => "class TakesName\n  def initialize(one)\n    @one = one\n  end\n  def go\n    given = @one.params\n    @NAME = given[:id]\n  end\nend\n" }),
  "tosend" => Form.new(head: "", index: "TakesName.new(self).go", files: { "app/models/takes_NAME.rb" => "class TakesName\n  def initialize(one)\n    @one = one\n  end\n  def go\n    @NAME = @one.public_send(:params)[:id]\n  end\nend\n" }),
  "tolib" => Form.new(head: "", index: "TakesName.new(self).go", files: { "lib/takes_NAME.rb" => "class TakesName\n  def initialize(one)\n    @one = one\n  end\n  def go\n    @NAME = @one.params[:id]\n  end\nend\n", "config/initializers/NAME.rb" => "require Rails.root.join(\"lib/takes_NAME\").to_s\n" }),
  "rightrequest" => Form.new(head: "", inner: "def seen = request.params[:id]", index: "seen", routes: "resources :NAMEs, only: %i[index show]"),
  "bycallback" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included { before_action :set_NAME, only: :show }\n  def set_NAME\n    #{READ}\n  end\nend\n", index: "Rails.logger.info(public_methods(false).size)\n"),
  "bycallbacktwo" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included { before_action :set_NAME, only: :show }\n  def set_NAME\n    #{READ}\n  end\nend\n", index: "1",
                              files: { "app/controllers/other_NAME_controller.rb" => "class OtherNameController < ActionController::Base\n  include HasName\n  skip_before_action :set_NAME\n  def set_NAME = super\nend\n" }, routes: "resources :NAMEs, only: %i[index show]\n  get \"/other_NAME\" => \"other_NAME#set_NAME\""),
  "bycallbackbelow" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included { before_action :set_NAME, only: :show }\n  def set_NAME\n    #{READ}\n  end\nend\n", index: "1",
                                files: { "app/controllers/below_NAME_controller.rb" => "class BelowNameController < NameController\n  before_action :set_NAME\n  def set_NAME = super\nend\n" }, routes: "resources :NAMEs, only: %i[index show]\n  get \"/below_NAME\" => \"below_NAME#index\""),
  "bycallbackkept" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included { before_action :set_NAME, only: :show }\n  FOUND = private def set_NAME\n    #{READ}\n  end\n  def go_NAME = send(FOUND)\nend\n", index: "go_NAME"),
  "bycallbackkepttwo" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included { before_action :set_NAME, only: :show }\n  def set_NAME\n    #{READ}\n  end\nend\n", index: "go_NAME",
                                  inner: "FOUND = def set_NAME = super\ndef go_NAME = send(FOUND)"),
  "bycallbackself" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included { before_action :set_NAME, only: :show }\n  def set_NAME\n    #{READ}\n  end\nend\n", index: "go_NAME",
                               files: { "app/models/goes_NAME.rb" => "module GoesName\n  def set_NAME = super\n  def go_NAME = method(GoesName.instance_methods(false).min_by(&:size) == :go_NAME ? GoesName.instance_methods(false).max_by(&:size) : :to_s).call\nend\n" }, inner: "include GoesName"),
  # The read stands in a block, and its value goes to a def.
  "blockown" => Form.new(head: "", inner: "before_action { keep_NAME(params[:id]) }\ndef keep_NAME(given) = @NAME = given", index: "1"),
  "blockdo" => Form.new(head: "", inner: "before_action do |one|\n  keep_NAME(params[:id])\nend\ndef keep_NAME(given)\n  @NAME = given\nend", index: "1"),
  "blockother" => Form.new(head: "", inner: "before_action do |one|\n  one.keep_NAME(one.params[:id])\nend\ndef keep_NAME(given)\n  @NAME = given\nend", index: "1"),
  "blocklambda" => Form.new(head: "", inner: "before_action -> { keep_NAME(params[:id]) }\ndef keep_NAME(given) = @NAME = given", index: "1"),
  "blockif" => Form.new(head: "", inner: "before_action(:look_NAME, if: -> { keep_NAME(params[:id]) })\ndef look_NAME = 1\ndef keep_NAME(given) = @NAME = given", index: "1"),
  "blockrescue" => Form.new(head: "", inner: "rescue_from(ArgumentError) do |e|\n  keep_NAME(params[:id])\n  head :ok\nend\ndef keep_NAME(given)\n  @NAME = given\nend", index: "raise ArgumentError"),
  "blockconcern" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included do\n    before_action do\n      keep_NAME(params[:id])\n    end\n  end\n  def keep_NAME(given)\n    @NAME = given\n  end\nend\n", index: "1"),
  "blockdefine" => Form.new(head: "", inner: "define_method(:find_NAME) do\n  keep_NAME(params[:id])\nend\ndef keep_NAME(given)\n  @NAME = given\nend"),
  "blockdefinein" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included do\n    define_method(:find_NAME) { keep_NAME(params[:id]) }\n  end\n  def keep_NAME(given)\n    @NAME = given\n  end\nend\n"),
  "blockconcernline" => Form.new(concern: "module HasName\n  extend ActiveSupport::Concern\n  included { before_action { keep_NAME(params[:id]) } }\n  def keep_NAME(given)\n    @NAME = given\n  end\nend\n", index: "1"),
  "blockconcernlib" => Form.new(files: { "lib/has_NAME.rb" => "module HasName\n  extend ActiveSupport::Concern\n  included { before_action { keep_NAME(params[:id]) } }\n  def keep_NAME(given)\n    @NAME = given\n  end\nend\n", "config/initializers/NAME.rb" => "require Rails.root.join(\"lib/has_NAME\").to_s\n" }, index: "1"),
  "righthandon" => Form.new(head: "", inner: "before_action :look_NAME\ndef look_NAME = take_NAME(params)\ndef take_NAME(given)\n  @NAME = given[:id]\nend", index: "1", routes: "resources :NAMEs, only: :show"),
  "rightblock" => Form.new(head: "", inner: "before_action :look_NAME\ndef look_NAME = keep_NAME(params[:id])\ndef keep_NAME(given) = @NAME = given", index: "1", routes: "resources :NAMEs, only: :show"),
  # Two concerns have a def of the callback's name (Has reads the key, Inner does not), and Has's runs for `index` all the same.
  "righttwo" => Form.new(concern: ON_SHOW, head: "include InnerName\n  include HasName", files: TWO, index: "1", routes: "resources :NAMEs, only: %i[index show]"),
  "twoown" => Form.new(concern: ON_SHOW, head: "include InnerName\n  include HasName\n  before_action :set_NAME", files: TWO, index: "1"),
  "twolater" => Form.new(concern: ON_SHOW, head: "include InnerName\n  include HasName\n  after_action :set_NAME, only: :index", files: TWO, index: "1"),
  "twosuper" => Form.new(concern: ON_SHOW, inner: "include InnerName", files: TWO.transform_values { _1.sub("= 1", "= super") }, index: "1"),
  "twobelow" => Form.new(concern: ON_SHOW, files: TWO.merge("app/controllers/below_NAME_controller.rb" => "class BelowNameController < NameController\n  skip_before_action :set_NAME\n  before_action :set_NAME, only: :index\nend\n"), index: "1", routes: "resources :NAMEs, only: %i[index show]\n  get \"/below_NAME\" => \"below_NAME#index\""),
  "twoset" => Form.new(concern: ON_SHOW, head: "include InnerName\n  include HasName\n  set_callback :process_action, :before, :set_NAME", files: TWO, index: "1"),
  "twoahead" => Form.new(concern: ON_SHOW, head: "prepend HasName\n  include InnerName\n  prepend_before_action :set_NAME", files: TWO, index: "1"),
  "twoaction" => Form.new(concern: ON_SHOW.sub("HasName", "HasName"), head: "include InnerName\n  include HasName", files: TWO, index: "1", routes: "resources :NAMEs, only: %i[index show]\n  get \"/set_NAME\" => \"NAMEs#set_NAME\""),
  "twomodel" => Form.new(concern: ON_SHOW, files: { "app/models/holds_NAME.rb" => "class HoldsName\n  include HasName rescue nil\n  attr_accessor :params\n  def set_NAME = super\nend\n" }, index: "1"),
  "extended" => Form.new(concern: IN_MODULE, head: "", index: "extend(HasName)\nfind_NAME"),
  "extendedelsewhere" => Form.new(concern: IN_MODULE, files: { "app/models/holds_NAME.rb" => "class HoldsName\n  attr_accessor :params\n  def self.make(row) = new.tap { |one| one.params = row }.extend(HasName)\n  def go = find_NAME\nend\n" }, routes: "resources :NAMEs, only: :show", index: "1"),
  "structhold" => Form.new(concern: IN_MODULE, files: { "app/models/holds_NAME.rb" => "HoldsName = Struct.new(:params) { include HasName }\n" }, routes: "resources :NAMEs, only: :show", index: "1"),
  "inpage" => Form.new(head: "", index: "render :index", files: { "app/helpers/NAME_helper.rb" => "module NameHelper\n  def find_NAME\n    #{READ}\n  end\nend\n", "app/views/NAMEs/index.html.erb" => "<%= find_NAME %>\n" }),
  "inpageconcern" => Form.new(concern: IN_MODULE.sub("module HasName\n", "module HasName\n  extend ActiveSupport::Concern\n  included { helper_method :find_NAME }\n"), index: "render :index", files: { "app/views/NAMEs/index.html.erb" => "<%= find_NAME %>\n" }),
  "bothhold" => Form.new(concern: IN_MODULE, index: "1", routes: "resources :NAMEs, only: %i[show]\n  get \"/two_NAME\" => \"two_NAME#index\"", files: { "app/controllers/two_NAME_controller.rb" => "class TwoNameController < ActionController::Base\n  include HasName\n  def index\n    find_NAME\n    head :ok\n  end\nend\n" })
}.freeze
fill = ->(text, name) { text.gsub("NAMEs", "#{name}s").gsub("NAME", name).gsub(/(?<!class_)Name(?=[^a-z]|Controller|Helper|\z)/) { name.capitalize }.gsub(/\bname_/, "#{name}_") }
names = only.empty? ? FORMS.keys : only
root = Dir.mktmpdir
Shop.copy(root, database: true)
app = File.read("#{root}/config/application.rb")
File.write("#{root}/config/application.rb", app.sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\"")) unless app.include?("action_controller/railtie")
File.write("#{root}/#{Sigfactory::Init::CONFIG}", "\nSigfactory.infer_types = true\n", mode: "a")
write = ->(path, text) { FileUtils.mkdir_p(File.dirname("#{root}/#{path}")) && File.write("#{root}/#{path}", text) }
names.each do |name|
  form = FORMS.fetch(name)
  body = "class NamesController < BASE\n  HEAD\n  skip_forgery_protection\n  INNER\n  def index\n    INDEX\n    head(:ok) unless performed?\n  end\n  def show\n    @own_NAME = params[:id]\n    #{"find_NAME\n    " if name.start_with?("right") && form.concern}head(:ok)\n  end\nend\n"
  text = body.sub("BASE", form.base).sub("HEAD", form.head).sub("INNER", form.inner).sub("INDEX", form.index).gsub("NamesController", "#{name.capitalize}sController")
  write.("app/controllers/#{name}s_controller.rb", fill.(text, name))
  write.("app/controllers/concerns/has_#{name}.rb", fill.(form.concern, name)) if form.concern
  form.files.each { |path, other| write.(fill.(path, name), fill.(other.gsub("< NameController", "< #{name.capitalize}sController"), name)) }
end
write.("config/routes.rb", "Rails.application.routes.draw do\n#{names.map { |name| "  #{fill.(FORMS.fetch(name).routes, name)}\n" }.join}end\n")
if ENV["KEEP"]
  puts root
end
status, out, err = Shop.sigfactory(root, "rbs")
abort "#{out}#{err}"[0, 1500] unless status == 0
rows = JSON.parse(File.read("#{root}/.sigfactory/results.json"))["variables"]
facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))["expansions"].to_h["route_parameters"] || []
names.each do |name|
  found = rows.select { _1["name"] == "@#{name}" }
  own = rows.find { _1["name"] == "@own_#{name}" }
  held = facts.select { _1["controller"].downcase.include?(name) }.map { "#{_1["controller"]}: #{_1["names"][/:\w+/]}" }
  types = found.map { "#{_1["owner"]} #{_1["type"] || "untyped"}" }.join(", ")
  # A query gives a path with no :id any value under the key, and nil where there is none.
  # A type that holds a list too, as that of every value of a query, is right.
  wrong = found.any? { _1["type"].to_s.match?(/String/) && !_1["type"].to_s.match?(/Array|untyped/) }
  verdict = name.start_with?("right") ? (wrong || own&.fetch("type", nil) ? "ok   " : "LOST ") : (wrong ? "TYPED" : "ok   ")
  puts "      #{(found.first || own).to_h["reason"].to_s[0, 230]}" if verdict == "LOST "
  puts "#{verdict} #{name}: #{types.empty? ? "no row" : types}; own #{own && own["type"] || "untyped"}; #{held.join(", ")}"
end
FileUtils.rm_rf(root) unless ENV["KEEP"]
