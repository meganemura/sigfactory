# frozen_string_literal: true

# Lets Rails run the controllers of forms.rb and says whether the page of `show` ran with nil in @parcel. Rails alone, no database.
#
#   BUNDLE_GEMFILE=<an app with Rails 8.1>/Gemfile bundle exec ruby pages.rb [NAMES]
ENV["RAILS_ENV"] = "production"
require "rails"
require "action_controller/railtie"
require "tmpdir"

FIND = "    @parcel = Parcel.find_by(code: params[:code])\n"
STOP = "    head(:not_found) unless @parcel\n"
SHOW = ->(more, tail = "", file: nil) { [{ "app/controllers/parcels_controller.rb" => "class ParcelsController < ApplicationController\n#{more}end\n#{tail}" }.merge(file || {}), %w[show], []] }
ACTION = ->(body, more = "", **o) { SHOW.("  def show\n#{FIND}#{body}  end\n#{more}", **o) }
KEPT = ->(more, find: STOP, head: "", **o) { files, = SHOW.("  before_action :find_parcel, only: :show\n#{head}  def show; end\n#{more}  private\n  def find_parcel\n#{FIND}#{find}  end\n", **o); [files, %w[show], [["find_parcel", ["show"]]]] }
OTHER = ->(text, path = "app/models/other.rb") { { file: { path => text } } }
require_relative "forms"

Parcel = Struct.new(:code) do
  def self.find_by(code:) = (new(code) if code == "1")
  def name = "parcel"
  def weight = 1
end
QUERIES = ["", "code=1", "raw=1", "one=a", "any=1", "title=t", "code=1&one=b", "code=1&a=", "one=parcel&code=1", "all[]="].freeze
only = ARGV
(only.empty? ? FORMS.keys : only).each_slice(4) do |names|
  names.map do |name|
    out, into = IO.pipe
    pid = fork do
      out.close
      root = Dir.mktmpdir
      (files,), = FORMS.fetch(name)
      pages = "#{root}/app/views"
      %w[parcels crates].each { |folder| FileUtils.mkdir_p("#{pages}/#{folder}") }
      %w[parcels crates].each { |folder| File.write("#{pages}/#{folder}/show.html.erb", "<% $seen << @parcel.nil? %>page") }
      app = Class.new(Rails::Application) do
        config.root = root
        config.eager_load = false
        config.logger = Logger.new(File::NULL)
        config.secret_key_base = "x"
        config.hosts.clear
      end
      app.initialize!
      app.routes.draw { %w[show list update other].each { |one| %w[parcels crates].each { |name| get "/#{name}/#{one}" => "#{name}##{one}" } } }
      ordered = files.sort_by { |path, _| [path.include?("application_controller") ? 0 : path.include?("named") ? 1 : path.include?("crates") ? 3 : 2, path.include?("parcels") ? 1 : 0] }
      Object.const_set(:ApplicationController, Class.new(ActionController::Base)) unless ordered.any? { |path, _| path.include?("application_controller") }
      ApplicationController.prepend_view_path(pages) if defined?(ApplicationController)
      failed = nil
      ordered.each do |path, text|
        eval(text.gsub("PARCELS", "Lower").gsub("PARCELC", "ParcelC"), TOPLEVEL_BINDING, path) # rubocop:disable Security/Eval
      rescue Exception => e # rubocop:disable Lint/RescueException
        failed = "#{path}: #{e.class} #{e.message.lines.first}"
      end
      ApplicationController.prepend_view_path(pages)
      $seen = []
      way = nil
      errors = []
      %w[parcels crates].each do |folder|
        next if folder == "crates" && !Object.const_defined?(:CratesController)

        %w[show list update other].each do |action|
          QUERIES.each do |query|
            before = $seen.size
            status, _, body = app.call(Rack::MockRequest.env_for("/#{folder}/#{action}?#{query}"))
            body.close if body.respond_to?(:close)
            way ||= "#{folder}/#{action}?#{query} (#{status})" if $seen[before..].any?
          rescue Exception => e # rubocop:disable Lint/RescueException
            errors << e.class
            way ||= "#{folder}/#{action}?#{query} (raised after the page)" if $seen[before..].any?
          end
        end
      end
      into.puts "#{name}: #{way ? "nil at #{way}" : "no nil"}, page ran #{$seen.size} times#{", #{failed}" if failed}#{" #{errors.tally}" if errors.any?}"
      into.flush
      exit!(0)
    end
    into.close
    [pid, out]
  end.each { |pid, out| puts out.read; Process.wait(pid) }
end
