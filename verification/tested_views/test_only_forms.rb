# frozen_string_literal: true

# Forms where only the test process has a helper, and names of Rails that such a helper takes. See run.rb.
base = eval(File.read("#{HERE}/forms.rb").sub(/^\[\n.*\z/m, "[label, spec, f, two, app]")) # rubocop:disable Security/Eval
_, _, f, = base
tag = "let(:shown) { helper.content_tag(:p, 'a') }"
lt = "module Loud\n  def content_tag(*) = 7\nend\n"
aa = { "app/helpers/aa_labels_helper.rb" => "module AaLabelsHelper\n  def parcel_label = 7\nend\n" }
[
 f["content_tag: Base.helper in support", support: lt + "ActionController::Base.helper(Loud)\n", body: tag],
 f["content_tag: Base.helper(Module.new)", support: "ActionController::Base.helper(Module.new { def content_tag(*) = 7 })\n", body: tag],
 f["content_tag: Base.helper block", support: "ActionController::Base.helper { def content_tag(*) = 7 }\n", body: tag],
 f["content_tag: ActionView::Base.include", support: lt + "ActionView::Base.include(Loud)\n", body: tag],
 f["content_tag: ActionView::Base.prepend", support: lt + "ActionView::Base.prepend(Loud)\n", body: tag],
 f["content_tag: initializer, test only", files: { "config/initializers/zz.rb" => "if Rails.env.test?\n  #{lt}  ActiveSupport.on_load(:action_controller_base) { helper Loud }\nend\n" }, body: tag],
 f["content_tag: a gem's module, test only", files: { "vendor/loud/loud.rb" => lt, "config/initializers/zz.rb" => "if Rails.env.test?\n  require Rails.root.join('vendor/loud/loud').to_s\n  ActiveSupport.on_load(:action_controller_base) { helper Loud }\nend\n" }, body: tag],
 f["order_path: Base.helper in support", support: "module Loud\n  def order_path(*) = 7\nend\nActionController::Base.helper(Loud)\n", body: "let(:shown) { helper.order_path(1) }"],
 f["no include_all in test, the far helper's group", files: aa.merge("config/initializers/aa.rb" => "Rails.application.config.action_controller.include_all_helpers = false if Rails.env.test?\n"), on: "AaLabelsHelper"],
 f["no include_all in test, by config/environments", files: aa.merge("config/environments/test.rb" => "Rails.application.configure do\n  config.action_controller.include_all_helpers = false\nend\n"), on: "AaLabelsHelper"],
 f["include_all set on Base in support", files: aa, support: "ActionController::Base.include_all_helpers = false\n", on: "AaLabelsHelper"],
 f["clear_helpers in support", files: aa, support: "ActionController::Base.clear_helpers\n", on: "AaLabelsHelper"],
 f["helpers_path in test puts another last", files: { "spec/helpers_two/zz_helper.rb" => "module ZzHelper\n  def parcel_label = 7\nend\n", "config/environments/test.rb" => "Rails.application.configure do\n  config.autoload_paths << Rails.root.join('spec/helpers_two').to_s\n  config.action_controller.helpers_path = [Rails.root.join('app/helpers').to_s, Rails.root.join('spec/helpers_two').to_s]\nend\n" }],
 f["no include_all everywhere, the far helper's group", files: aa.merge("config/initializers/aa.rb" => "Rails.application.config.action_controller.include_all_helpers = false\n"), on: "AaLabelsHelper"],
 f["ApplicationHelper made in support by Module.new", support: "ApplicationHelper = Module.new { def parcel_label = 7 }\n"],
 f["a nested group names another helper", files: aa, body: "let(:shown) { helper.parcel_label }\n  describe(AaLabelsHelper) { it { puts \"\\nREAL \#{shown.class}\" } }"],
 f["Rails.env.development? differs", files: { "app/helpers/zz_helper.rb" => "module ZzHelper\n  if Rails.env.test?\n    def parcel_label = 7\n  end\nend\n" }],
]
