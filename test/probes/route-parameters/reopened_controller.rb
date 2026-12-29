# frozen_string_literal: true

# Standalone Shop bundle probe. After boot a test can reopen a new
# object under a name previously held by an ordinary library class.
require "tmpdir"
require "action_controller"
require "active_support/test_case"
require "action_controller/test_case"

class TicketController < ActionController::Base
end

class TicketControllerTest < ActionController::TestCase
end

class Printer
  def mark = 2
end

class Label
  def early_path = 17
end

routes = ActionDispatch::Routing::RouteSet.new
routes.draw do
  get "/later", to: "ticket#index", as: :later
  get "/early", to: "ticket#index", as: :early
end
TicketController.include(routes.url_helpers)
Object.send(*[:const_set, :Printer, TicketController])

class Printer
  def later_path = 17
end

test = TicketControllerTest.new("test_paths")
test.instance_variable_set(:@routes, routes)
test.instance_variable_set(:@controller, TicketController.new.tap { _1.set_request!(ActionDispatch::TestRequest.create) })
raise unless test.later_path == 17 && test.early_path == "/early"

# Even one def at a single location may run twice on different classes.
Dir.mktmpdir do |dir|
  file = File.join(dir, "ink.rb")
  File.write(file, "class Ink; def early_path = 17; end")
  require file
  Object.send('CONST_SET'.downcase, :Ink, TicketController)
  load file
  raise unless test.early_path == 17
end
