# A library that writes a variable of a class of the app, and files outside the check. Each name is its own.
SHOP = { "write" => {
  "app/models/cs_control.rb" => "class CsControl\n  def self.start = @csc = 1\n  def self.v = @csc\nend\n",
  "app/models/cs_order.rb" => "class CsOrder < ApplicationRecord\n  self.table_name = \"orders\"\n  def self.start = @quoted_table_name = 1\n  def self.held = @quoted_table_name\nend\n",
  "app/models/cs_order2.rb" => "class CsOrder2 < ApplicationRecord\n  self.table_name = \"orders\"\n  def self.held = @content_columns ||= 1\nend\n",
  "app/controllers/cs_controller.rb" => "class CsController < ActionController::Base\n  def self.held = @controller_name ||= 1\nend\n",
  "app/models/cs_task.rb" => "class CsTask\n  def self.start = @cst = 1\n  def self.v = @cst\nend\n", "lib/tasks/cs.rake" => "task(:cs) { CsTask.instance_exec { @cst = \"s\" } }\n",
  "app/models/cs_init.rb" => "class CsInit\n  def self.start = @csi = 1\n  def self.v = @csi\nend\n", "config/initializers/cs.rb" => "Rails.application.config.to_prepare { CsInit.instance_exec { @csi = \"s\" } }\n",
  "app/models/cs_erb.rb" => "class CsErb\n  def self.start = @cse = 1\n  def self.v = @cse\nend\n", "app/views/cards/_cs.html.erb" => "<% CsErb.instance_exec { @cse = \"s\" } %>\n",
  "app/models/cs_test.rb" => "class CsTest\n  def self.start = @cste = 1\n  def self.v = @cste\nend\n", "test/models/cs_test_test.rb" => "class CsTestTest < ActiveSupport::TestCase\n  test(\"a\") { CsTest.instance_exec { @cste = \"s\" } }\nend\n",
  "app/models/concerns/cs_con.rb" => "module CsCon\n  extend ActiveSupport::Concern\n  class_methods do\n    def cs_set = @cscon = \"s\"\n  end\nend\n", "app/models/cs_conc.rb" => "class CsConc\n  include CsCon\n  def self.start = @cscon = 1\n  def self.v = @cscon\nend\n",
  "app/models/cs_own.rb" => "class CsOwn < ApplicationRecord\n  self.table_name = \"orders\"\n  def self.start = @cso = 1\n  def self.v = @cso\nend\n",
} }.freeze
CASES = [["an Active Record class, own", nil, "1", "CsOwn.v"], ["control", nil, "1", "CsControl.v"], ["Active Record writes it", nil, "\"s\"", "CsOrder.held"], ["Active Record writes it, a memo", nil, "[1]", "CsOrder2.held"], ["Action Controller writes it", nil, "\"cs\"", "CsController.held"],
  ["a rake file", nil, "\"s\"", "CsTask.v"], ["an initializer", nil, "\"s\"", "CsInit.v"], ["a template", nil, "\"s\"", "CsErb.v"], ["a test", nil, "\"s\"", "CsTest.v"], ["class_methods of a concern", nil, "\"s\"", "CsConc.v"]].freeze
