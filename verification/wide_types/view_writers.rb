# frozen_string_literal: true

# Writes two views into a copy of the shop, each with a variable that main
# leaves untyped for the order of a read and a write. In both, a controller
# that the reason does not name gives the variable another class.
#
#   ruby view_writers.rb SHOP_COPY
#   sigfactory rbs && sigfactory untyped | grep "@note\|@heading"
FILES = {
  "app/controllers/application_controller.rb" => <<~R,
    class ApplicationController < ActionController::Base
      before_action :set_heading, only: :index

      private

      def set_heading
        @heading = Coupon.new
      end
    end
  R
  # The order of index is the first reason main finds for @note.
  "app/controllers/notes_controller.rb" => <<~R,
    class NotesController < ApplicationController
      def index
        return render(:index) if params[:draft]

        @note = Coupon.new
      end

      def show
        @note = Coupon.new
      end
    end
  R
  # It renders a page of the notes with a customer.
  "app/controllers/boards_controller.rb" => <<~R,
    class BoardsController < ApplicationController
      def index
        @note = Customer.new
        render "notes/show"
      end
    end
  R
  # It shares the layout and no class above it with the others.
  "app/controllers/pages_controller.rb" => <<~R,
    class PagesController < ActionController::Base
      layout "application"

      before_action :set_heading

      def show = nil

      private

      def set_heading
        @heading = Customer.new
      end
    end
  R
  "app/views/notes/index.html.erb" => "<%= @note.code %>\n",
  "app/views/notes/show.html.erb" => "<%= @note.code %>\n",
  "app/views/pages/show.html.erb" => "page\n",
  "app/views/layouts/application.html.erb" => "<%= @heading.code %><%= yield %>\n",
  "config/sigfactory.rb" => "Sigfactory.check_templates = true\nSigfactory.infer_types = true\n"
}.freeze
require "fileutils"
root = ARGV.fetch(0)
FILES.each do |path, text|
  target = File.join(root, path)
  FileUtils.mkdir_p(File.dirname(target))
  old = path.start_with?("config/") && File.exist?(target) ? File.read(target) : ""
  File.write(target, old + text)
end
