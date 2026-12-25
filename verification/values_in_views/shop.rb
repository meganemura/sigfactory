# frozen_string_literal: true

# Runs `sigfactory check` over the controllers of forms.rb in one booted copy of the shop, each under a name of its own, and says
# whether the call on @parcel in the page of `show` is refused. "taken" is a page that the check reads without the nil,
# and "shown" the type that a helper gets for the variable.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby shop.rb CHECKOUT NAME...
checkout, *names = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"
FIND = "    @parcel = Parcel.find_by(code: params[:code])\n"
STOP = "    head(:not_found) unless @parcel\n"
SHOW = ->(more, tail = "", file: nil) { [{ "app/controllers/parcels_controller.rb" => "class ParcelsController < ApplicationController\n#{more}end\n#{tail}" }.merge(file || {}), %w[show], []] }
ACTION = ->(body, more = "", **o) { SHOW.("  def show\n#{FIND}#{body}  end\n#{more}", **o) }
KEPT = ->(more, find: STOP, head: "", **o) { files, = SHOW.("  before_action :find_parcel, only: :show\n#{head}  def show; end\n#{more}  private\n  def find_parcel\n#{FIND}#{find}  end\n", **o); [files, %w[show], [["find_parcel", ["show"]]]] }
OTHER = ->(text, path = "app/models/other.rb") { { file: { path => text } } }
FOREIGN = ->(files, more = "", line = "") { ACTION.("    return head(:not_found) unless @parcel\n#{line}", more, file: files) }
require_relative "forms"

root = Dir.mktmpdir
Shop.copy(root, database: true)
File.write("#{root}/#{Sigfactory::Init::CONFIG}", "\nSigfactory.infer_types = true\nSigfactory.check_templates = true\n", mode: "a")
app = File.read("#{root}/config/application.rb")
File.write("#{root}/config/application.rb", app.sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\"")) unless app.include?("action_controller/railtie")
write = ->(path, text) { FileUtils.mkdir_p(File.dirname("#{root}/#{path}")) && File.write("#{root}/#{path}", text) }
own = names.to_h { |name| [name, name.delete("_")] }
names.each do |name|
  (files,), = FORMS.fetch(name)
  word = own.fetch(name)
  files.each do |path, text|
    text = text.gsub("ParcelsController", "#{word.capitalize}Controller").gsub("Parcel.find_by(code:", "Customer.find_by(email:").gsub(/\bParcel\b/, "Customer").gsub("parcels/", "#{word}/").gsub(/(?<=@parcel)\.name/, ".email")
    text = text.gsub("ApplicationController", "ActionController::Base").gsub(/\b(Wipe|Loose|Other|Crates|Tool|Sweeper|Low)(?=\b|Controller)/) { "#{$1}#{word}" }.gsub("announce_all", "announce_all#{word}").gsub(/StorePARCELS\b/, "Store#{word.capitalize}").gsub("PARCEL", "Parcel")
    text = text.gsub(/(?<=def )name|(?<=nil\.)name|(?<=:)name|(?<=\[)name(?=\])/, "email") if name.start_with?("nil_answers")
    write.(path.sub("parcels_controller", "#{word}_controller").sub("parcels_plain", "parcels").sub(/(wipe|loose|other|crates|tool|sweeper|parcels_low|announce_all|announce|store)/) { "#{$1.sub("parcels_", "")}#{word}" }, text)
  end
  write.("app/views/#{word}/show.html.erb", "<%= @parcel.email %>\n<%= shown#{word}(@parcel) %>\n")
  # What the page hands to a helper has the type that the rounds give the variable there.
  write.("app/helpers/shown#{word}_helper.rb", "module Shown#{word}Helper\n  def shown#{word}(one) = one.to_s\nend\n")
end
write.("config/routes.rb", "Rails.application.routes.draw do\n#{own.values.map { |word| "  get \"/#{word}\" => \"#{word}#show\"\n  get \"/#{word}/list\" => \"#{word}#list\"\n" }.join}end\n")
status, out, err = Shop.sigfactory(root, "rbs")
abort "#{names.join(" ")}: #{out}#{err}"[0, 700] unless status == 0
said = Shop.sigfactory(root, "check", "--no-baseline").first(2).join.lines
views = File.read("#{root}/sig/sigfactory/_views.rbs")
rows = JSON.parse(File.read("#{root}/.sigfactory/results.json"))["parameters"]
own.each do |name, word|
  type = views.split("Sigfactory::Views::").find { _1.start_with?("#{word.capitalize}Controller") }.to_s[/@parcel: (.*)/, 1] || "untyped"
  given = rows.find { _1["method"] == "shown#{word}" }
  puts "#{name}: shown #{given ? given["type"] || "untyped" : "nothing"}, #{type == "untyped" ? "untyped" : said.any? { _1.include?("app/views/#{word}/show") } ? "refused" : "taken"}"
end
puts said.grep(/views/).first(3) if ENV["SAY"]
puts JSON.parse(File.read("#{root}/.sigfactory/results.json"))["variables"].select { _1["name"] == "@parcel" }.map(&:inspect) if ENV["SAY"]
FileUtils.rm_rf(root)
