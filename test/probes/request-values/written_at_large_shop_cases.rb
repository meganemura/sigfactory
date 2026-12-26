# frozen_string_literal: true

# The app writes the parameters in a way whose key the rule does not read, so
# every key counts as written: another way a controller, before an initializer is handed what stands there.
# :odd is no value of a request, so a type that names only a request's classes
# does not hold it.
# [name, nil, run-time value, target]
# The filter of each controller, and the read of its action.
FORMS = {
  "merge!" => ["params.merge!(KEY: :odd)", "params[:KEY]"],
  "with_defaults!" => ["params.with_defaults!(KEY: :odd)", "params[:KEY]"],
  "through a local" => ["given = params\n    given[:KEY] = :odd", "params[:KEY]"],
  "through a public send" => ["params.public_send(:[]=, :KEY, :odd)", "params[:KEY]"],
}.freeze
SHOP = {
  "write" => FORMS.values.each_with_index.flat_map do |(filter, read), at|
    key = "key_#{at}"
    [["app/models/kept#{at}.rb", "class Kept#{at}\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n"],
      ["app/controllers/way#{at}_controller.rb", "class Way#{at}Controller < ActionController::Base\n  before_action :alter\n  def show = @told = Kept#{at}.new(#{read.gsub("KEY", key)}).told\n\n  private\n\n  def alter\n    #{filter.gsub("KEY", key)}\n  end\nend\n"]]
  end.to_h,
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = FORMS.keys.each_with_index.map { |form, at| [form, nil, ":odd", "Kept#{at}#initialize(item)"] }.freeze
