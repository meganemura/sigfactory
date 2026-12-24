# frozen_string_literal: true

# A template that reads the request gives no controller a `params` of its own.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/paged_crate.rb" => "class PagedCrate\n  def title = \"a\"\n  def put(size) = @size = size\nend\nclass PagedShelf\n  def go = PagedCrate.new.put(1)\nend\n",
    "app/controllers/paged_controller.rb" => "class PagedController < ActionController::Base\n  def index\n    @whole = params[:include].to_s.include?(\"lines\")\n  end\nend\n",
    "app/views/paged/index.html.erb" => "<% if params[:q].present? %>\n  <p><%= params[:q] %></p>\n<% end %>\n",
    "app/views/paged/_row.html.erb" => "<% [1].each do |row| %>\n  <%= link_to row, params[:back] %>\n<% end %>\n"
  }
}.freeze
CASES = [
  ["right, beside a template that reads the params", nil, "\"a\"", "PagedCrate#title"],
  ["right, an argument there", nil, "1", "PagedCrate#put"]
].freeze
