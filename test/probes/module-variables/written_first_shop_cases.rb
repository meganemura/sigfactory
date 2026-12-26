# A concern whose before_action writes a variable first, and the ways another
# object, or an action that no callback runs for, reads it unset. Each form
# has a controller, a concern, and a route of its own.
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
          skip_before_action :set_spec
          def index = render(plain: read_spec.inspect)
        end
        it("has none") { get :index }
      end
    RUBY
  },
  "view" => {
    "test/helpers/view_reads_test.rb" => <<~'RUBY'
      require "test_helper"
      class ViewReadsTest < ActionView::TestCase
        def self.before_action(*) = nil
        include ViewReads
        test("has none") { assert_nil read_view }
      end
    RUBY
  },
  "skip" => {
    "app/controllers/other_skips_controller.rb" => "class OtherSkipsController < ActionController::Base\n  include SkipReads\n  skip_before_action :set_skip, only: :show\n\n  def show = render(plain: read_skip.inspect)\nend\n"
  },
  "below" => {
    "app/controllers/small_belows_controller.rb" => "class SmallBelowsController < BelowsController\n  skip_before_action :set_below\nend\n"
  },
  "plain" => {
    "app/models/plain_note.rb" => "class PlainNote\n  def self.before_action(*) = nil\n  include PlainReads\n  def text = read_plain\nend\n"
  },
  "early" => {
    "app/controllers/early_firsts_controller.rb" => "class EarlyFirstsController < ActionController::Base\n  before_action :read_early\n  include EarlyReads\n\n  def show = head(:ok)\nend\n"
  },
  "rescue" => {
    "app/controllers/rescue_firsts_controller.rb" => "class RescueFirstsController < ActionController::Base\n  before_action { raise KeyError }\n  rescue_from(KeyError) { render plain: read_rescue.inspect }\n  include RescueReads\n\n  def show = head(:ok)\nend\n"
  },
  "outer" => {
    "app/controllers/concerns/outer_reads.rb" => "module OuterReads\n  extend ActiveSupport::Concern\n\n  included { before_action :set_outer }\n\n  private\n\n  def set_outer\n    @outer = \"x\" if params[:outer]\n  end\n\n  def read_outer = @outer\nend\n"
  }
}.freeze

SHOP = {
  "write" => FORMS.each_with_object({}) do |(word, more), files|
    name = word.capitalize
    files["app/controllers/#{word}s_controller.rb"] = "class #{name}sController < ActionController::Base\n  include #{name}Reads\n\n  def show = render(plain: read_#{word}.inspect)\nend\n"
    files["app/controllers/concerns/#{word}_reads.rb"] = "module #{name}Reads\n  extend ActiveSupport::Concern\n\n  included { before_action :set_#{word} }\n\n  private\n\n  def set_#{word}\n    @#{word} = \"x\"\n  end\n\n  def read_#{word} = @#{word}\nend\n"
    files.merge!(more)
  end.merge("config/routes.rb" => "Rails.application.routes.draw do\n#{FORMS.keys.map { "  get \"/#{_1}s\", to: \"#{_1}s#show\"\n" }.join}  get \"/page_shows\", to: \"page_shows#show\"\n  get \"/builder_shows\", to: \"builder_shows#show\"\n  get \"/other_skips\", to: \"other_skips#show\"\n  get \"/small_belows\", to: \"small_belows#show\"\n  get \"/early_firsts\", to: \"early_firsts#show\"\n  get \"/rescue_firsts\", to: \"rescue_firsts#show\"\nend\n"),
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze

CASES = [
  ["every taker writes it first (right)", nil, "'x'", "RightReads#read_right"],
  ["a page extends itself with the concern", nil, "nil", "PageReads#read_page"],
  ["a page in builder extends itself with the concern", nil, "nil", "BuilderReads#read_builder"],
  ["the controller of a spec skips the callback", nil, "nil", "SpecReads#read_spec"],
  ["a test of a view includes the concern", nil, "nil", "ViewReads#read_view"],
  ["another controller skips the callback", nil, "nil", "SkipReads#read_skip"],
  ["a controller below skips the callback", nil, "nil", "BelowReads#read_below"],
  ["a plain class includes the concern", nil, "nil", "PlainReads#read_plain"],
  ["a callback ahead of the write reads it", nil, "nil", "EarlyReads#read_early"],
  ["a handler of an error ahead of the write reads it", nil, "nil", "RescueReads#read_rescue"],
  ["the callback writes it on some ways only", nil, "nil", "OuterReads#read_outer"]
].freeze
