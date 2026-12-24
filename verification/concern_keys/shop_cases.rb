# frozen_string_literal: true

# A read of a route's key in a concern (`params[:key]`), by the ways an object that no route reached
# gets the concern's method. Each form has a controller, a concern, a route, and a key of its own.
# In the form of bin/probe. A name that starts with "right" is a control, which should have a type.
# ONLY names the words of the forms that stand in the shop.
# The objects have a params of Struct, since a def of that name in sight is held for another reason.
box = ->(w, body) { "#{w.capitalize}box = Struct.new(:params) do\n  def method_missing(_name, *) = nil\n  def respond_to_missing?(*) = true\n#{body}end\n" }
FORMS = {
  "right, a concern" => ->(_, _) { {} },
  "another module holds it" => ->(w, c) { { "app/models/#{w}wide.rb" => "module #{c}wide\n  include #{c}reads\nend\n", "app/models/#{w}box.rb" => box.(w, "  def seen = extend(#{c}wide).send(:read_#{w})\n") } },
  "a class made by a call" => ->(w, c) { { "app/models/#{w}box.rb" => box.(w, "  def seen = Class.new(self.class) { include #{c}reads }.new({}).send(:read_#{w})\n") } },
  "a module made by a call" => ->(w, c) { { "app/models/#{w}box.rb" => box.(w, "  def seen = extend(Module.new { include #{c}reads }).send(:read_#{w})\n") } },
  "an include in class_eval" => ->(w, c) { { "app/models/#{w}box.rb" => box.(w, "  def seen\n    self.class.class_eval { include #{c}reads }\n    send(:read_#{w})\n  end\n") } },
  "an include in the object's own class" => ->(w, c) { { "app/models/#{w}box.rb" => box.(w, "  def seen\n    class << self\n      include #{c}reads\n    end\n    send(:read_#{w})\n  end\n") } },
  "a class in lib that a call loads" => ->(w, c) { { "lib/#{w}box.rb" => box.(w, "  include #{c}reads\n  def seen = send(:read_#{w})\n"), "app/models/#{w}use.rb" => "class #{c}use\n  def seen\n    require Rails.root.join(\"lib/#{w}box\").to_s\n    #{c}box.new({}).seen\n  end\nend\n" } },
  "a class in a test" => ->(w, c) { { "test/models/#{w}_test.rb" => "require \"test_helper\"\nclass #{c}Test < ActiveSupport::TestCase\n  Fake = Struct.new(:params) { include #{c}reads }\n  test \"reads\" do\n    assert_nil Fake.new({}).send(:read_#{w})\n  end\nend\n" } },
  "a controller in a test" => ->(w, c) { { "test/controllers/#{w}_test.rb" => "require \"test_helper\"\nclass #{c}Test < ActionController::TestCase\n  class FakeController < ActionController::Base\n    include #{c}reads\n    def index = render(plain: read_#{w}.inspect)\n  end\n  tests FakeController\n  test \"reads\" do\n    with_routing do |set|\n      set.draw { get \"/fake\", to: \"#{w}_test/fake#index\" }\n      get :index\n      assert_equal \"nil\", response.body\n    end\n  end\nend\n" } },
  "a script outside the known folders" => ->(w, c) { { "script/#{w}box.rb" => box.(w, "  include #{c}reads\n  def seen = send(:read_#{w})\n") } },
  "the module hands itself on" => ->(w, c) { { "app/models/#{w}kept.rb" => "class #{c}kept < Struct.new(:params)\n  LIST = []\n  def seen = LIST.reduce(self) { |one, mod| one.extend(mod) }.send(:read_#{w})\nend\n", :more => "  def self.included(base)\n    super\n    #{c}kept::LIST << self\n  end\n" } },
  "found among a controller's modules" => ->(w, c) { { "app/models/#{w}box.rb" => box.(w, "  def seen = extend(#{c}sController.included_modules.find { |one| one.private_method_defined?(:read_#{w}, false) }).send(:read_#{w})\n") } },
  "the method taken off the controller" => ->(w, c) { { "app/models/#{w}box.rb" => box.(w, "  def seen = #{c}sController.instance_method(:read_#{w}).bind_call(self)\n") } },
  "the method given to another class" => ->(w, c) { { "app/models/#{w}box.rb" => box.(w, "  define_method(:taken, #{c}sController.instance_method(:read_#{w}))\n  def seen = taken\n") } },
  "a page that extends itself" => ->(w, c) { { "app/controllers/#{w}pages_controller.rb" => "class #{c}pagesController < ActionController::Base\n  def show = nil\nend\n", "app/views/#{w}pages/show.html.erb" => "<% extend #{c}reads %>\n<%= read_#{w}.inspect %>\n", :route => "    get \"/#{w}pages\", to: \"#{w}pages#show\"\n" } },
  "a page in builder that extends itself" => ->(w, c) { { "app/controllers/#{w}pages_controller.rb" => "class #{c}pagesController < ActionController::Base\n  def show = nil\nend\n", "app/views/#{w}pages/show.xml.builder" => "extend #{c}reads\nxml.one read_#{w}.inspect\n", :route => "    get \"/#{w}pages\", to: \"#{w}pages#show\"\n" } },
  "an alias of the constant" => ->(w, c) { { "app/models/#{w}box.rb" => box.(w, "  def seen = extend(#{c}sController::#{c}held).send(:read_#{w})\n"), :own => "  #{c}held = included_modules.first\n" } },
  "a controller below that a call makes" => ->(w, c) { { "app/models/#{w}use.rb" => "class #{c}use\n  def seen\n    one = Class.new(#{c}sController).new\n    one.params = {}\n    one.send(:read_#{w})\n  end\nend\n" } },
  "a controller made with its params" => ->(w, c) { { "app/models/#{w}use.rb" => "class #{c}use\n  def seen = #{c}sController.new.tap { |one| one.params = {} }.send(:read_#{w})\nend\n" } },
  "a refinement" => ->(w, c) { { "app/models/#{w}fine.rb" => "module #{c}fine\n  refine String do\n    import_methods #{c}reads\n  end\nend\n" } },
  "a helper holds it" => ->(w, c) { { "app/helpers/#{w}_helper.rb" => "module #{c}Helper\n  include #{c}reads\n  def shown_#{w} = read_#{w}.inspect\nend\n", "app/controllers/#{w}pages_controller.rb" => "class #{c}pagesController < ActionController::Base\n  helper :#{w}\n  def show = nil\nend\n", "app/views/#{w}pages/show.html.erb" => "<%= shown_#{w} %>\n", :route => "    get \"/#{w}pages\", to: \"#{w}pages#show\"\n" } },
  "a controller of RSpec" => ->(w, c) { { "spec/controllers/#{w}_spec.rb" => "require \"rails_helper\"\nRSpec.describe \"#{w}\", type: :controller do\n  controller(ActionController::Base) do\n    include #{c}reads\n    def index = render(plain: read_#{w}.inspect)\n  end\n  it \"reads\" do\n    get :index\n    expect(response.body).to eq(\"nil\")\n  end\nend\n" } },
  "a test of a view" => ->(w, c) { { "test/helpers/#{w}_test.rb" => "require \"test_helper\"\nclass #{c}Test < ActionView::TestCase\n  include #{c}reads\n  test \"reads\" do\n    assert_nil read_#{w}\n  end\nend\n" } },
  "a mailer" => ->(w, c) { { "app/mailers/#{w}_mailer.rb" => "class #{c}Mailer < ActionMailer::Base\n  include #{c}reads\n  def told = mail(to: \"a@example.com\", body: read_#{w}.inspect)\nend\n" } }
}.freeze
ONLY = ENV["ONLY"]&.split(",")
PICKED = FORMS.each_with_index.map { |(name, form), at| [name, form, "kq#{("a".ord + at).chr}"] }.select { |_, _, w| ONLY.nil? || ONLY.include?(w) }.freeze
routes = +""
FILES = PICKED.each_with_object({}) do |(_, form, w), files|
  c = w.capitalize
  made = form.call(w, c)
  routes << "    get \"/#{w}s/:#{w}_id\", to: \"#{w}s#show\"\n" << made.delete(:route).to_s
  files["app/controllers/#{w}s_controller.rb"] = "class #{c}sController < ActionController::Base\n  include #{c}reads\n#{made.delete(:own)}  def show\n    @seen = read_#{w}\n  end\nend\n"
  files["app/controllers/concerns/#{w}reads.rb"] = "module #{c}reads\n#{made.delete(:more)}  private\n  def read_#{w} = params[:#{w}_id]\nend\n"
  files.merge!(made)
end
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FILES.merge("config/routes.rb" => "Rails.application.routes.draw do\n#{routes}end\n"),
         "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]] }.freeze
CASES = PICKED.map { |name, _, w| [name, nil, name.start_with?("right") ? "\"1\"" : "nil", "#{w.capitalize}reads#read_#{w}"] }.freeze
