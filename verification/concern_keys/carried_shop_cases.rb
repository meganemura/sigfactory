# frozen_string_literal: true

# A concern that reads a key of the route, given to an object that no route reached by a module
# that includes the concern: the text that does it names the outer module alone. In the form of
# bin/probe, all in one booted shop; ONLY holds the words of the forms to lay.
FORMS = {
  "right" => {},
  "view" => { "test/helpers/view_outer_test.rb" => "require \"test_helper\"\nclass ViewOuterTest < ActionView::TestCase\n  include ViewOuter\n  test(\"no key\") { assert_nil read_view }\nend\n" },
  "page" => { "app/controllers/page_shows_controller.rb" => "class PageShowsController < ActionController::Base\n  def show\n  end\nend\n",
              "app/views/page_shows/show.html.erb" => "<% extend PageOuter %>\n<%= read_page %>\n" },
  "help" => { "app/controllers/help_shows_controller.rb" => "class HelpShowsController < ActionController::Base\n  helper HelpOuter\n\n  def show\n  end\nend\n",
              "app/views/help_shows/show.html.erb" => "<%= read_help %>\n" },
  "spec" => { "spec/controllers/spec_outer_spec.rb" => "RSpec.describe ActionController::Base, type: :controller do\n  controller do\n    include SpecOuter\n    def index = render(plain: read_spec.inspect)\n  end\n  it(\"no key\") { get :index }\nend\n" }
}.freeze
KEPT = FORMS.slice(*(ENV["ONLY"]&.split(",") || FORMS.keys)).freeze
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => KEPT.each_with_object({}) do |(word, more), files|
    name = word.capitalize
    files["app/controllers/#{word}s_controller.rb"] = "class #{name}sController < ActionController::Base\n  include #{name}Reads\n\n  def show\n    @seen = read_#{word}\n  end\nend\n"
    files["app/controllers/concerns/#{word}_outer.rb"] = "module #{name}Outer\n  include #{name}Reads\nend\n" unless word == "right"
    files["app/controllers/concerns/#{word}_reads.rb"] = "module #{name}Reads\n  private\n\n  def read_#{word} = params[:box_id]\nend\n"
    files.merge!(more)
  end.merge("config/routes.rb" => "Rails.application.routes.draw do\n#{KEPT.keys.map { "  get \"/#{_1}s/:box_id\", to: \"#{_1}s#show\"\n" }.join}  get \"/page_shows\", to: \"page_shows#show\"\n  get \"/help_shows\", to: \"help_shows#show\"\nend\n"),
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = KEPT.keys.map { |word| [word, nil, word == "right" ? "\"1\"" : "nil", "#{word.capitalize}Reads#read_#{word}"] }.freeze
