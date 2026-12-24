SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => {
 "app/controllers/parcels_controller.rb" => "class ParcelsController < ActionController::Base\n  helper ParcelsHelper\n  def show\n    @output_buffer = 1\n    @parcel = \"a\"\n    render :show\n  end\n  def text = helpers.held\n  def kept = @output_buffer\n  def later = @kept = kept\nend\n",
 "app/helpers/parcels_helper.rb" => "module ParcelsHelper\n  def held = @output_buffer\n  def parcel = @parcel\n  def swap\n    @output_buffer = 3\n  end\n  def swapped\n    swap\n    @output_buffer\n  end\nend\n",
 "app/views/parcels/show.html.erb" => "<%= @parcel %><%= @output_buffer.to_s %><%= parcel %>",
 "app/services/parcel_box.rb" => "class ParcelBox\n  def initialize = @output_buffer = \"x\"\n  def out = @output_buffer\nend\n" } }.freeze
CASES = [["helper", nil, ":odd", "ParcelsHelper#held"], ["swapped", nil, ":odd", "ParcelsHelper#swapped"], ["parcel", nil, "\"a\"", "ParcelsHelper#parcel"], ["controller", nil, "1", "ParcelsController#kept"], ["controller text", nil, ":odd", "ParcelsController#text"], ["own class", nil, "\"x\"", "ParcelBox#out"]].freeze
