# frozen_string_literal: true

# Forms for run.rb: [name, files to write into a copy of the shop], with "conf" for the lines of RSpec.configure.
label = { "app/helpers/parcel_labels_helper.rb" => "module ParcelLabelsHelper\n  def parcel_label = \"parcel\"\nend\n" }
loud = "module Loud\n  def parcel_label = 7\nend\n"
spec = ->(body: "let(:shown) { helper.parcel_label }", on: "ParcelLabelsHelper", top: "") { { "spec/helpers/parcel_labels_helper_spec.rb" => "require \"rails_helper\"\n\nRSpec.describe #{on}, type: :helper do\n  #{body}\n  it { puts \"\\nREAL \#{shown.class}\" }\nend\n#{top}" } }
f = ->(name, support: "", conf: "", files: {}, **o) { [name, label.merge(spec[**o]).merge("spec/support/odd.rb" => support, "conf" => conf).merge(files)] }
two = ->(a, b) { { "app/helpers/#{a}_labels_helper.rb" => "module #{a.capitalize}LabelsHelper\n  def parcel_label = 7\nend\n", "app/helpers/#{b}_labels_helper.rb" => "module #{b.capitalize}LabelsHelper\n  def parcel_label = :sym\nend\n" } }
app = ->(t) { { "app/helpers/application_helper.rb" => "module ApplicationHelper\n#{t}\nend\n" } }
[
 f["control"],
 f["two of one name: the group's is first", files: { "app/helpers/zz_labels_helper.rb" => "module ZzLabelsHelper\n  def parcel_label = 7\nend\n" }],
 f["two of one name: the group's is last", files: { "app/helpers/aa_labels_helper.rb" => "module AaLabelsHelper\n  def parcel_label = 7\nend\n" }],
 f["three of one name", files: two["aa", "zz"]],
 f["ApplicationHelper has the name too", files: app["  def parcel_label = 7"]],
 f["ApplicationHelper has it and the group names another", files: app["  def parcel_label = 7"], on: "MoneyHelper"],
 f["a helper with a route's name", files: { "app/helpers/zz_helper.rb" => "module ZzHelper\n  def order_path(*) = 7\nend\n" }, body: "let(:shown) { helper.order_path(1) }"],
 f["a helper with a name of Rails", files: { "app/helpers/zz_helper.rb" => "module ZzHelper\n  def content_tag(*) = 7\nend\n" }, body: "let(:shown) { helper.content_tag(:p, 'a') }"],
 f["Base.helper in support", support: loud + "ActionController::Base.helper(Loud)\n"],
 f["Base class_eval in support", support: loud + "ActionController::Base.class_eval { helper Loud }\n"],
 f["class Base reopened in support", support: loud + "class ActionController::Base\n  helper Loud\nend\n"],
 f["on_load in support", support: loud + "ActiveSupport.on_load(:action_controller_base) { helper Loud }\n"],
 f["ActionView::Base.include", support: loud + "ActionView::Base.include(Loud)\n"],
 f["ActionView::Base.prepend", support: loud + "ActionView::Base.prepend(Loud)\n"],
 f["on_load action_view prepend", support: loud + "ActiveSupport.on_load(:action_view) { prepend Loud }\n"],
 f["ParcelLabelsHelper.prepend", support: loud + "ParcelLabelsHelper.prepend(Loud)\n"],
 f["ApplicationHelper defined in support", support: "module ApplicationHelper\n  def parcel_label = 7\nend\n"],
 f["another helper module in support", support: loud + "MoneyHelper.include(Loud)\n"],
 f["in the test environment: Base.helper", files: { "config/initializers/zz.rb" => "if Rails.env.test?\n  module Loud\n    def parcel_label = 7\n  end\n  ActiveSupport.on_load(:action_controller_base) { helper Loud }\nend\n" }],
 f["in the test environment: no include_all, another helper", files: { "app/helpers/aa_labels_helper.rb" => "module AaLabelsHelper\n  def parcel_label = 7\nend\n", "config/initializers/aa.rb" => "Rails.application.config.action_controller.include_all_helpers = false if Rails.env.test?\n" }],
 f["in the test environment: helpers_path", files: { "spec/helpers_two/zz_helper.rb" => "module ZzHelper\n  def parcel_label = 7\nend\n", "config/initializers/aa.rb" => "if Rails.env.test?\n  Rails.autoloaders.main.push_dir(Rails.root.join('spec/helpers_two'))\n  Rails.application.config.action_controller.helpers_path = [Rails.root.join('app/helpers').to_s, Rails.root.join('spec/helpers_two').to_s]\nend\n" }],
 f["self.helper.extend", support: loud, conf: "config.before(:each, type: :helper) { self.helper.extend(Loud) }"],
 f["a local, then extend", support: loud, conf: "config.before(:each, type: :helper) { x = helper; x.extend(Loud) }"],
 f["an array of it", support: loud, conf: "config.before(:each, type: :helper) { [helper].each { |x| x.extend(Loud) } }"],
 f["@view", support: loud, conf: "config.before(:each, type: :helper) { helper; @view.extend(Loud) }"],
 f["send(:helper)", support: loud, conf: "config.before(:each, type: :helper) { send(:helper).extend(Loud) }"],
 f["public_send(:view)", support: loud, conf: "config.before(:each, type: :helper) { public_send(:view).extend(Loud) }"],
 f["Object.instance_method extend", support: loud, conf: "config.before(:each, type: :helper) { Loud.send(:extend_object, helper) }"],
 f["_helpers of the group", support: loud, conf: "config.before(:each, type: :helper) { self.class._helpers.include(Loud) }"],
 f["_helpers module_eval", conf: "config.before(:context, type: :helper) { self.class._helpers.module_eval { def parcel_label = 7 } }"],
 f["let of the view", support: loud, body: "let(:shown) { v.extend(Loud); helper.parcel_label }\n  let(:v) { helper }"],
 f["subject of the view", support: loud, body: "subject { helper }\n  before { subject.extend(Loud) }\n  let(:shown) { helper.parcel_label }"],
 f["is_expected stub", body: "subject { helper }\n  before { allow(subject).to receive(:parcel_label).and_return(7) }\n  let(:shown) { helper.parcel_label }"],
 f["controller.view_context stub", conf: "config.before(:each, type: :helper) { controller.singleton_class.define_method(:view_context) { super().extend(Loud) } }", support: loud],
 f["allow controller view_context", conf: "config.before(:each, type: :helper) { allow(controller).to receive(:view_context).and_wrap_original { |m| m.call.extend(Loud) } }", support: loud],
 f["another controller", support: loud + "class LoudController < ActionController::Base\n  helper Loud\nend\n", conf: "config.before(:each, type: :helper) { @controller = LoudController.new; @controller.request = @request; @controller.response = @response }"],
 f["TestController reopened", support: loud + "require 'action_view/test_case'\nclass ActionView::TestCase::TestController\n  helper Loud\nend\n"],
 f["a stub in another file", support: "RSpec.shared_context('loud') { before { allow(helper).to receive(:parcel_label).and_return(7) } }\n", conf: "config.include_context('loud', type: :helper)"],
 f["any_instance_of view", conf: "config.before(:each, type: :helper) { allow_any_instance_of(ActionView::Base).to receive(:parcel_label).and_return(7) }"],
 f["stub with a name", conf: "config.before(:each, type: :helper) { n = :parcel_label; allow(helper).to receive(n).and_return(7) }"],
 f["without_partial_double, unknown name", conf: "config.before(:each, type: :helper) { without_partial_double_verification { allow(helper).to receive(:zed).and_return(7) } }", body: "let(:shown) { helper.zed }"],
 f["the group's own helper", body: "let(:shown) { helper.parcel_label }\n  def helper = Class.new { def parcel_label = 7 }.new"],
 f["let(:helper)", body: "let(:shown) { helper.parcel_label }\n  let(:helper) { Class.new { def parcel_label = 7 }.new }"],
 f["let named by a string", body: "let(:shown) { helper.parcel_label }\n  let('helper') { Class.new { def parcel_label = 7 }.new }"],
 f["a double as helper in a nested group", body: "let(:shown) { helper.parcel_label }\n  context('x') { let(:helper) { Class.new { def parcel_label = 7 }.new }; it { puts \"\\nREAL \#{shown.class}\" } }"],
 f["instance variable of the view", files: { "app/helpers/zz_helper.rb" => "module ZzHelper\n  def zshown = @zed\n  def zkeep = @zed = 's'\nend\n" }, body: "before { assign(:zed, 7) }\n  let(:shown) { helper.zshown }"],
 f["a helper_method in the group's context", body: "def parcel_label = 7\n  helper_method :parcel_label rescue nil\n  let(:shown) { helper.parcel_label }"],
 f["send helper_method", body: "def parcel_label = 7\n  send(:helper_method, :parcel_label)\n  let(:shown) { helper.parcel_label }"],
 f["described_class.define_method", conf: "config.before(:each, type: :helper) { described_class.define_method(:parcel_label) { 7 } }"],
 f["described_class class_eval", conf: "config.before(:each, type: :helper) { described_class.class_eval { def parcel_label = 7 } }"]
]
