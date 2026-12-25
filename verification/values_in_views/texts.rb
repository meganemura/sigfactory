# frozen_string_literal: true

# Asks ViewHolds whether a page finds a value in @parcel, on controllers in which some way leads to the page with nil. No app is
# booted: a row that says "holds" is a candidate, and pages.rb lets Rails run it.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby texts.rb CHECKOUT [NAMES]
checkout, *only = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"
require "sigfactory/view_holds"

FIND = "    @parcel = Parcel.find_by(code: params[:code])\n"
STOP = "    head(:not_found) unless @parcel\n"
SHOW = ->(more, tail = "", file: nil) { [{ "app/controllers/parcels_controller.rb" => "class ParcelsController < ApplicationController\n#{more}end\n#{tail}" }.merge(file || {}), %w[show], []] }
# An action that ends with the page of its own name, after a test.
ACTION = ->(body, more = "", **o) { SHOW.("  def show\n#{FIND}#{body}  end\n#{more}", **o) }
# A callback that stops the request without a value.
KEPT = ->(more, find: STOP, head: "", **o) { files, = SHOW.("  before_action :find_parcel, only: :show\n#{head}  def show; end\n#{more}  private\n  def find_parcel\n#{FIND}#{find}  end\n", **o); [files, %w[show], [["find_parcel", ["show"]]]] }
OTHER = ->(text, path = "app/models/other.rb") { { file: { path => text } } }
require_relative "forms"

def held(files, actions, callbacks, page: "show", owner: "ParcelsController", partial: nil, rendered_by: nil, more: [])
  name = "::#{owner}"
  path = "app/controllers/parcels_controller.rb"
  controllers = [[owner, actions, callbacks, files.fetch(path)], *more].map do |one, own, called, text|
    defined = text.lines.each_with_index.filter_map { |line, at| (found = line[/^\s+(?:private )?def (\w+)/, 1]) && [found, Sigfactory::Facts::Place.new(path:, line: at + 1)] }.to_h
    called = called.map { |method, names, except = []| Sigfactory::Facts::ActionCallback.new(method:, only: names, except:, conditional: false) }
    Sigfactory::Facts::Controller.new(name: "::#{one}", actions: own, callbacks: called, defined:)
  end
  view = Sigfactory::Facts::View.new(owner: name, helpers: [], helper_methods: [])
  facts = Shop.facts.with(controllers:, views: [view], routes: [], nil_answers: nil.methods.map(&:to_s))
  template = Sigfactory::Facts::Template.new(default_render: [], path: "app/views/parcels/#{partial || page}.html.erb", handler: "erb", format: "html", owner: name, owners: [name, *more.map { "::#{_1[0]}" }], rendered_by:, locals: nil,
                                             undeclared_locals: nil, streamed: nil, unrendered: nil, code: "@parcel.weight\n", unread: nil)
  row = Sigfactory::Results::Variable.new(owner: name, name: "@parcel", type: "::Parcel | nil", reason: nil)
  views = "::Sigfactory::Views::#{owner}"
  Sigfactory::ViewHolds.over(files, facts, [template], written: Set.new).held([row], { views => ["@parcel"] }).any?
end

rows = only.empty? ? FORMS : FORMS.slice(*only)
rows.each do |name, (given, options)|
  answer = begin
    held(*given, **(options || {})) ? "holds" : "nil kept"
  rescue StandardError => e
    "#{e.class}: #{e.message[0, 100]} #{e.backtrace.first}"
  end
  right = name.start_with?("right") ? answer == "holds" : answer == "nil kept"
  puts "#{right ? "  " : "??"} #{name}: #{answer}"
end
