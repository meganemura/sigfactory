# bin/rails runner passed_self.rb: which object a view helper hands on as self, by the ways a helper reaches an object
require "action_controller/railtie"; require "action_view/test_case"; require "minitest"
module Minitest; def self.autorun; end; end
def show(n) = (puts "#{n.ljust(34)} #{(yield rescue "ERR #{$!.class} #{$!.message[0,110]}")}")
module MessagesHelper; def ctx = Pres.new(self).context; def path = Pres.new(self).context.root_path; end
class Pres; attr_reader :context; def initialize(c) = @context = c; end
R = ActionDispatch::Routing::RouteSet.new; R.draw { root to: "x#y" }
class AppController < ActionController::Base; include R.url_helpers; helper MessagesHelper; end
k = ->(o) { "#{o.class} view=#{o.is_a?(ActionView::Base)} testcase=#{o.is_a?(ActionView::TestCase)}" }
show("control: view_context") { v = AppController.new.tap { _1.request = ActionDispatch::TestRequest.create }.view_context; k.(v.ctx) + " " + v.path }
class Plain1; include AppController._helpers; end
show("include Controller._helpers") { k.(Plain1.new.ctx) }
class Plain2; include AppController::HelperMethods; end
show("include Controller::HelperMethods") { k.(Plain2.new.ctx) }
show("extend(_helpers)") { k.(Object.new.extend(AppController._helpers).ctx) }
class MessagesHelperTest < ActiveSupport::TestCase; include ActionView::TestCase::Behavior; end
show("TestCase::Behavior, by test's name") { k.(MessagesHelperTest.new("x").tap { _1.send(:setup_with_controller) }.ctx) }
show("Controller.helpers") { k.(AppController.helpers.ctx) }
show("Controller.helpers root_path") { AppController.helpers.path }
show("helper proxy of ActionView::Base") { ActionView::Base.empty.extend(AppController._helpers).path }
class Eng; def x = 1; end
class Late < ActionMailer::Base; helper MessagesHelper; end
show("a mailer's view root_path") { v = Late.new.view_context; k.(v.ctx) + " " + v.path }
Object.include(MessagesHelper)
show("top level include, a String") { k.("s".ctx) }
class Array; def pres = Pres.new(self); end
