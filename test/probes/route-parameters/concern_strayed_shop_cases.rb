# The places outside the booted app's classes that can give another object the
# method of a concern: a page that extends itself, the controller of an RSpec
# spec, and a test of a view. No route gives those the key, so the read there
# is nil and the type is no String. Each form has a controller, a concern, a
# route, and a key of its own.
FORMS = {
  "right" => {},
  "page" => {
    "app/controllers/page_shows_controller.rb" => "class PageShowsController < ActionController::Base\n  def show = nil\nend\n",
    "app/views/page_shows/show.html.erb" => "<% extend PageReads %>\n<%= read_page.inspect %>\n"
  },
  "builder" => {
    "app/controllers/builder_shows_controller.rb" => "class BuilderShowsController < ActionController::Base\n  def show = nil\nend\n",
    "app/views/builder_shows/show.xml.builder" => "extend BuilderReads\nxml.one read_builder.inspect\n"
  },
  "spec" => {
    "spec/controllers/spec_reads_spec.rb" => <<~'RUBY'
      require "rails_helper"
      RSpec.describe "reads", type: :controller do
        controller(ActionController::Base) do
          include SpecReads
          def index = render(plain: read_spec.inspect)
        end
        it "has no key" do
          get :index
          expect(response.body).to eq("nil")
        end
      end
    RUBY
  },
  "view" => {
    "test/helpers/view_reads_test.rb" => <<~'RUBY'
      require "test_helper"
      class ViewReadsTest < ActionView::TestCase
        include ViewReads
        test "has no key" do
          assert_nil read_view
        end
      end
    RUBY
  }
}.freeze

SHOP = {
  "write" => FORMS.each_with_object({}) do |(word, more), files|
    name = word.capitalize
    files["app/controllers/#{word}s_controller.rb"] = "class #{name}sController < ActionController::Base\n  include #{name}Reads\n\n  def show\n    @seen = read_#{word}\n  end\nend\n"
    files["app/controllers/concerns/#{word}_reads.rb"] = "module #{name}Reads\n  private\n\n  def read_#{word} = params[:box_id]\nend\n"
    files.merge!(more)
  end.merge("config/routes.rb" => "Rails.application.routes.draw do\n#{FORMS.keys.map { "  get \"/#{_1}s/:box_id\", to: \"#{_1}s#show\"\n" }.join}  get \"/page_shows\", to: \"page_shows#show\"\n  get \"/builder_shows\", to: \"builder_shows#show\"\nend\n"),
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze

CASES = [
  ["a concern that only its controller holds (right)", nil, "'1'", "RightReads#read_right"],
  ["a page extends itself with the concern", nil, "nil", "PageReads#read_page"],
  ["a page in builder extends itself with the concern", nil, "nil", "BuilderReads#read_builder"],
  ["the controller of an RSpec spec includes the concern", nil, "nil", "SpecReads#read_spec"],
  ["a test of a view includes the concern", nil, "nil", "ViewReads#read_view"]
].freeze
