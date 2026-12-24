# frozen_string_literal: true

# Code of the app that puts another value under a key of the parameters, one
# way a controller, before an initializer is handed what stands there.
# :odd is no value of a request, so a type that names only a request's classes
# does not hold it.
# [name, nil, run-time value, target]
# The filter of each controller, and the read of its action.
FORMS = {
  "a filter writes the key" => ["params[:KEY] = :odd", "params[:KEY]"],
  "store" => ["params.store(:KEY, :odd)", "params[:KEY]"],
  "merge!" => ["params.merge!(KEY: :odd)", "params[:KEY]"],
  "with_defaults!" => ["params.with_defaults!(KEY: :odd)", "params[:KEY]"],
  "a writer behind an or" => ["params[:KEY] ||= :odd", "params[:KEY]"],
  "several values at once" => ["params[:KEY], size = :odd, 1", "params[:KEY]"],
  "the path's parameters" => ["request.path_parameters[:KEY] = :odd", "params[:KEY]"],
  "through a local" => ["given = params\n    given[:KEY] = :odd", "params[:KEY]"],
  "through a public send" => ["params.public_send(:[]=, :KEY, :odd)", "params[:KEY]"],
  "a key of text" => ["params[\"KEY\"] = :odd", "params[:KEY]"],
  "under a key" => ["params[:KEY][:inner] = :odd", "params[:KEY][:inner]"],
  "under a key by merge!" => ["params[:KEY].merge!(inner: :odd)", "params[:KEY][:inner]"],
  "under a required key" => ["params.require(:KEY)[:inner] = :odd", "params[:KEY][:inner]"],
  "under a key through a local" => ["given = params[:KEY]\n    given[:inner] = :odd", "params[:KEY][:inner]"],
  "a hash under a key" => ["params[:KEY] = { inner: :odd }", "params[:KEY][:inner]"]
}.freeze
SHOP = {
  "write" => FORMS.values.each_with_index.flat_map do |(filter, read), at|
    key = "key_#{at}"
    [["app/models/kept#{at}.rb", "class Kept#{at}\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n"],
      ["app/controllers/way#{at}_controller.rb", "class Way#{at}Controller < ActionController::Base\n  before_action :alter\n  def show = @told = Kept#{at}.new(#{read.gsub("KEY", key)}).told\n\n  private\n\n  def alter\n    #{filter.gsub("KEY", key)}\n  end\nend\n"]]
  end.push(
    ["app/models/keptplain.rb", "class Keptplain\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n"],
    ["app/controllers/plain_controller.rb", "class PlainController < ActionController::Base\n  def show = @told = Keptplain.new(params[:untouched]).told\nend\n"]
  ).to_h,
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = FORMS.keys.each_with_index.map { |form, at| [form, nil, ":odd", "Kept#{at}#initialize(item)"] }.push(["a key that nothing writes", nil, "\"a\"", "Keptplain#initialize(item)"]).freeze
