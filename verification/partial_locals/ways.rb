# frozen_string_literal: true

# Ways a local of a partial holds a value that the rule on paper does not
# count. Each row has its own views. The last argument is what the rule's
# sites pass, so the classes it would write, and the block renders by
# another way. A partial says what its local held with $seen.
require "active_model"
require "action_controller"
require "action_view"
require "active_job"
require "tmpdir"
require "fileutils"

ActionController::Base.logger = nil
Record = Struct.new(:title) do
  include ActiveModel::Conversion
  extend ActiveModel::Naming
  def persisted? = true
  def id = 1
  def to_key = [1]
end
class Comment < Record; end
class Post < Record; end
class Memo < Post; end
class Reply < Record
  def self.model_name = ActiveModel::Name.new(self, nil, "Comment")
end
class ApplicationController < ActionController::Base; end
class CommentsController < ApplicationController; end
module Admin
  class CommentsController < ApplicationController; end
end

ROWS = []
def row(name, files, claimed)
  Dir.mktmpdir do |dir|
    files.each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")); File.write("#{dir}/#{path}", text) }
    [ApplicationController, CommentsController, Admin::CommentsController].each { _1.view_paths = [dir] }
    ActionView::LookupContext::DetailsKey.clear
    $seen = []
    error = begin
      yield dir
      nil
    rescue Exception => e # rubocop:disable Lint/RescueException
      e
    end
    error = error.cause while error&.cause
    outside = $seen.reject { |value| claimed.any? { _1 === value } }
    ROWS << [name, claimed, $seen, outside, error]
  end
end
def show(controller, template, **assigns) = controller.renderer.render(template:, assigns:)

SIZE = "<%# locals: (size: nil, **) %><% $seen << size %>"
one = Comment.new("a")

# --- which partial a record renders
row("a record rendered by a controller in a namespace", { "admin/comments/index.html.erb" => "<%= render @one, size: 2 %>", "admin/comments/_comment.html.erb" => SIZE }, [Symbol, nil]) { show(Admin::CommentsController, "admin/comments/index", one:) }
row("a record of a class below the type", { "comments/index.html.erb" => "<%= render @post, size: 2 %>", "memos/_memo.html.erb" => SIZE }, [Symbol, nil]) { show(CommentsController, "comments/index", post: Memo.new("a")) }
row("a class with another model_name", { "comments/index.html.erb" => "<%= render @reply, size: 2 %>", "comments/_comment.html.erb" => SIZE }, [Symbol, nil]) { show(CommentsController, "comments/index", reply: Reply.new("a")) }

# --- what the partial around a partial gets
box = "<%# locals: (comment: nil, comment_counter: nil, size: nil, **) %><% $seen << comment << comment_counter %><%= yield if block_given? %>"
row("layout: beside object:", { "comments/index.html.erb" => "<%= render partial: \"comment\", object: @one, layout: \"box\" %>", "comments/_comment.html.erb" => "a", "comments/_box.html.erb" => box }, [nil]) { show(CommentsController, "comments/index", one:) }
row("layout: beside collection:", { "comments/index.html.erb" => "<%= render partial: \"comment\", collection: [@one], layout: \"box\" %>", "comments/_comment.html.erb" => "a", "comments/_box.html.erb" => box }, [nil]) { show(CommentsController, "comments/index", one:) }
row("spacer_template: beside collection:", { "comments/index.html.erb" => "<%= render partial: \"comment\", collection: [@one, @one], spacer_template: \"box\" %>", "comments/_comment.html.erb" => "a", "comments/_box.html.erb" => box }, [nil]) { show(CommentsController, "comments/index", one:) }

# --- a name that is spelled another way
row("a slash in front", { "comments/index.html.erb" => "<%= render \"/comments/comment\", size: 2 %>", "comments/_comment.html.erb" => SIZE }, [Symbol, nil]) { show(CommentsController, "comments/index") }
row("two slashes", { "comments/index.html.erb" => "<%= render \"comments//comment\", size: 2 %>", "comments/_comment.html.erb" => SIZE }, [Symbol, nil]) { show(CommentsController, "comments/index") }
row("a path from the controller's own folder", { "comments/index.html.erb" => "<%= render \"parts/comment\", size: 2 %>", "comments/parts/_comment.html.erb" => SIZE }, [Symbol, nil]) { show(CommentsController, "comments/index") }
row("a path with two dots", { "comments/index.html.erb" => "<%= render \"posts/../comments/comment\", size: 2 %>", "comments/_comment.html.erb" => SIZE, "posts/_a.html.erb" => "" }, [Symbol, nil]) { show(CommentsController, "comments/index") }
row("template: with the underscore", { "comments/_comment.html.erb" => SIZE }, [Symbol, nil]) { ApplicationController.renderer.render(template: "comments/_comment", locals: { size: 2 }) }
row("a controller's render with the underscore", { "comments/_comment.html.erb" => SIZE }, [Symbol, nil]) { ApplicationController.renderer.render("comments/_comment", locals: { size: 2 }) }
row("a name with its format", { "comments/index.html.erb" => "<%= render \"comments/comment.html\", size: 2 %>", "comments/_comment.html.erb" => SIZE }, [Symbol, nil]) { show(CommentsController, "comments/index") }
class CommentsController
  def edit = render(partial: true, locals: { size: 2 })
end
row("partial: true in an action", { "comments/_edit.html.erb" => SIZE }, [Symbol, nil]) do
  c = CommentsController.new; c.set_request!(ActionDispatch::Request.new(Rack::MockRequest.env_for("/"))); c.set_response!(CommentsController.make_response!(c.request)); c.process(:edit)
end

# --- a call that no file of the app shows
row("render inline: with a render in its text", { "comments/_comment.html.erb" => SIZE }, [Symbol, nil]) { ApplicationController.renderer.render(inline: "<%= render 'comments/comment', size: 2 %>") }
row("a view path that an action adds", { "comments/index.html.erb" => "<%= render \"comments/comment\", size: 2 %>", "themes/dark/comments/_comment.html.erb" => SIZE, "comments/_comment.html.erb" => "a" }, [Symbol, nil]) do |dir|
  CommentsController.prepend_view_path("#{dir}/themes/dark"); show(CommentsController, "comments/index")
end
module NestedFields
  # Stands for a gem's helper: it names the partial after the association.
  def link_to_add(association, **locals) = render(partial: "#{association.to_s.singularize}_fields", locals:)
end
ApplicationController.helper(NestedFields)
row("a gem's helper that builds the name", { "comments/index.html.erb" => "<%= link_to_add :parts, size: 2 %>", "comments/_part_fields.html.erb" => SIZE }, [Symbol, nil]) { show(CommentsController, "comments/index") }

if ENV["TURBO"]
  %w[app/helpers/turbo/streams/action_helper app/models/turbo/streams/tag_builder app/models/concerns/turbo/broadcastable].each do |file|
    module Turbo; module Streams; end; end
    require "#{ENV["TURBO"]}/#{file}"
  end
  row("turbo_stream.replace of a record alone", { "comments/_comment.html.erb" => SIZE }, [Symbol]) { Turbo::Streams::TagBuilder.new(CommentsController.new.tap { |c| c.set_request!(ActionDispatch::Request.new(Rack::MockRequest.env_for("/"))) }.view_context).replace(one) }
  class Note < Record
    def self.after_create_commit(*) = nil
    def self.after_update_commit(*) = nil
    def self.after_destroy_commit(*) = nil
    include Turbo::Broadcastable
    broadcasts_to :itself
  end
  # What the callback of broadcasts_to renders, as Turbo::StreamsChannel does.
  row("broadcasts_to in a model", { "notes/_note.html.erb" => SIZE }, [Symbol]) { ApplicationController.render(formats: [:html], **Note.new("a").send(:broadcast_rendering_with_defaults, {})) }
end

# --- a value that Rails puts in the record's place
require "global_id"
require "rails"
require "action_text"
require "#{Gem.loaded_specs["actiontext"].full_gem_path}/app/helpers/action_text/content_helper"
class User < Record
  include GlobalID::Identification
  include ActionText::Attachable
  def self.find(*) = new("a")
  def self.primary_key = "id"
end
ActiveSupport.on_load(:action_text_content) {}
GlobalID.app = "shop"
SignedGlobalID.verifier = ActiveSupport::MessageVerifier.new("s" * 32)
row("a record attached to a rich text", { "comments/index.html.erb" => "<%= render_action_text_content(@content) %>", "users/_user.html.erb" => "<%# locals: (user:, size: 1, **) %><% $seen << user %>" }, [User]) do
  ApplicationController.helper(ActionText::ContentHelper)
  ActionText::ContentHelper.allowed_attributes = nil
  content = ActionText::Content.new(ActionText::Attachment.from_attachable(User.new("a")).to_html)
  show(CommentsController, "comments/index", content:)
end

# --- what a job hands on in place of the value
{ "a SafeBuffer" => "a".html_safe, "a HashWithIndifferentAccess" => { a: 1 }.with_indifferent_access, "a Hash" => { a: 1 }, "a Symbol" => :a, "a Range" => (1..2), "a Duration" => 1.day, "a Set" => Set[1], "a Struct" => one, "a DateTime" => DateTime.now, "an Array" => [1], "a Rational" => 1r }.each do |name, value|
  got = ActiveJob::Arguments.deserialize(ActiveJob::Arguments.serialize([{ locals: { size: value } }])).first[:locals][:size] rescue (puts("job  #{name}: #{$!.class}"); next)
  puts "job  #{name}: #{value.class} arrives as #{got.class}"
end

ROWS.each do |name, claimed, seen, outside, error|
  puts "#{outside.empty? ? "fits " : "WRONG" } #{name}: #{claimed.map { _1 || "nil" }.join(" | ")}, holds #{seen.map { |v| v.nil? ? "nil" : v.class.to_s }.join(", ")}#{" #{error.class}: #{error.message.lines.first.strip[0, 90]}" if error}"
end
puts "#{ROWS.count { !_1[3].empty? }} of #{ROWS.size} wrong"
