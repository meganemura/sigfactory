# frozen_string_literal: true

# A controller a form. A concern's before_action writes @zone and zone_name
# reads it; each odd form gives a way to the read ahead of the write.
SHOW = "def show = render(plain: zone_name.to_s)"
LOOK = ->(body) { "prepend_before_action :look\n#{SHOW}\nprivate def look\n  #{body}\nend" }
FORMS = {
  "Held" => [SHOW],
  "Alias" => ["#{SHOW}\nalias index show", nil, "before_action :set_zone, only: :show"],
  "AliasMethod" => ["#{SHOW}\nalias_method :index, :show", nil, "before_action :set_zone, only: :show"],
  "Defined" => ["#{SHOW}\ndefine_method(:index, instance_method(:show))", nil, "before_action :set_zone, only: :show"],
  "SkipIndex" => ["#{SHOW}\nalias index show\nskip_before_action :set_zone, only: :index"],
  "Missing" => ["#{SHOW}\nprivate def action_missing(name) = show", nil, "before_action :set_zone, only: :show"],
  "MethodMissing" => ["#{SHOW}\ndef method_missing(name, *) = zone_name.to_s\ndef respond_to_missing?(*) = true"],
  "MethodObject" => [LOOK.("method(:zone_name).call.to_s")],
  "SendSelf" => [LOOK.("send(:zone_name).to_s")],
  "SendText" => [LOOK.("__send__(\"zone_name\").to_s")],
  "InstanceExec" => [LOOK.("instance_exec(&:zone_name) rescue instance_eval { zone_name.to_s }")],
  "TapSelf" => [LOOK.("tap { |c| c.send(:zone_name).to_s }")],
  "ThenSelf" => [LOOK.("self.then { _1.send(:zone_name).to_s }")],
  "MapSelf" => [LOOK.("[self].each { |c| c.send(:zone_name).to_s }")],
  "BindCall" => [LOOK.("self.class.instance_method(:zone_name).bind_call(self).to_s")],
  "EvalText" => [LOOK.("eval(\"zone_name\").to_s")],
  "SetThenHalt" => [SHOW, "return if performed?\n@zone = \"west\""],
  "Respond" => [SHOW, "respond_to do |format|\n  format.html { @zone = \"west\" }\n  format.any { }\nend"],
  "RenderString" => [SHOW, "return render_to_string(plain: \"a\") if params[:a]\n@zone = \"west\""],
  "BodyAway" => ["prepend_after_action { nil }\n#{SHOW}", "params[:a] ? (head(:ok); self.response_body = nil; @_response_body = nil) : (@zone = \"west\")"],
  "OwnHead" => ["#{SHOW}\nprivate def head(*) = nil", "return head(:ok) if params[:a]\n@zone = \"west\""],
  "OwnRedirect" => ["include Quiet\n#{SHOW}", "return redirect_to(\"/\") if params[:a]\n@zone = \"west\""],
  "OwnPerformed" => ["#{SHOW}\ndef performed? = false", "return head(:ok) if params[:a]\n@zone = \"west\""],
  "Payload" => ["#{SHOW}\ndef append_info_to_payload(payload)\n  super\n  payload[:zone] = zone_name\nend\nprepend_before_action { head(:ok) if params[:a] }"],
  "Etag" => ["etag { zone_name }\n#{SHOW}\nprepend_before_action { fresh_when(\"a\") if params[:a] }"],
  "RateLimit" => ["rate_limit to: 1, within: 1.minute, by: -> { zone_name.to_s }, prepend: true, store: ActiveSupport::Cache::MemoryStore.new\n#{SHOW}"],
  "RateName" => ["rate_limit to: 1, within: 1.minute, by: :zone_name, prepend: true, store: ActiveSupport::Cache::MemoryStore.new\n#{SHOW}"],
  "IfName" => ["prepend_before_action :look, if: :zone_name\n#{SHOW}\nprivate def look = nil"],
  "ProcObject" => ["prepend_before_action(Class.new { def before(c) = c.send(:zone_name) }.new)\n#{SHOW}"],
  "LayoutName" => ["layout :zone_name\ndef show = render(html: \"a\", layout: true)\nprepend_before_action { render(html: \"a\", layout: true) if params[:a] }"],
  "SuperRead" => ["#{SHOW}\nprepend_before_action :look\nprivate def look = lead.to_s\nprivate def lead = zone_name"],
  "Rescued" => [SHOW, "@zone = Integer(params[:a] || \"x\").to_s\nrescue ArgumentError\nnil"],
  "Loop" => [SHOW, "loop do\n  break if params[:a]\n  @zone = \"west\"\n  break\nend"],
  "Thrown" => [SHOW, "catch(:done) do\n  throw :done if params[:a]\n  @zone = \"west\"\nend"],
  "Shadow" => ["#{SHOW}\nprivate def set_zone = nil"],
  "ShadowSuper" => ["#{SHOW}\nprivate def set_zone\n  super unless params[:a]\nend"],
  "SkipIf" => ["skip_before_action :set_zone, if: -> { params[:a] }\n#{SHOW}"],
  "Twice" => ["prepend_before_action :zone_name\n#{SHOW}"],
  "Process" => ["#{SHOW}\ndef process(name, *)\n  zone_name.to_s\n  super\nend"],
  "Options" => ["#{SHOW}\ndef url_options = super.merge(zone: zone_name)\nprepend_before_action { url_for(controller: \"home\") rescue nil }"],
  "Current" => ["#{SHOW}\nprivate def look\n  return if params[:a]\n  zone_name.to_s\nend\nprepend_before_action :look, only: %i[show]"],
  "ViewContext" => ["#{SHOW}\ndef view_context = super.tap { zone_name.to_s }\nprepend_before_action { view_context }"],
  "InstanceGet" => [LOOK.("instance_variable_get(:@zone).to_s; render_to_string(inline: \"<%= @zone %>\")")],
  "Ensure" => ["def show = render(plain: zone_name.to_s)\ndef process_action(*)\n  super\nensure\n  zone_name.to_s\nend\nprepend_before_action { head(:ok) if params[:a] }"]
}.freeze
ODD = %w[Held]
def self.zoned(name, body, macro) = "module #{name}Zoned\n  extend ActiveSupport::Concern\n  included do\n    #{macro}\n  end\n  private def set_zone\n    #{body}\n  end\n  private def zone_name = @zone\nend\n"
FILES = FORMS.flat_map do |name, (body, write, macro)|
  [["app/controllers/#{name.gsub(/(?<!^)([A-Z])/, "_\\1").downcase}_controller.rb", "class #{name}Controller < ActionController::Base\n  include #{name}Zoned\n#{body.gsub(/^/, "  ")}\nend\n"],
   ["app/controllers/concerns/#{name.gsub(/(?<!^)([A-Z])/, "_\\1").downcase}_zoned.rb", zoned(name, write || "@zone = \"west\"", macro || "before_action :set_zone")]]
end.to_h.merge("app/controllers/concerns/quiet.rb" => "module Quiet\n  private def redirect_to(*) = nil\nend\n")
