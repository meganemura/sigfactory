# frozen_string_literal: true

class SequenceExample < ActiveRecord::Base
  def preview
    label = :text
    format = label
    result = render_preview(format, missing_title, later)
    raise "unexpected following statement #{result}"
  end

  def later
    raise "unexpected later argument"
  end

  def render_preview(*)
    raise "unexpected dispatch"
  end
end
