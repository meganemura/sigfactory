# frozen_string_literal: true

class ReaderExample < ActiveRecord::Base
  def preview
    label = default_label
    format = label
    self.caption
    render_preview(format, missing_title)
    raise "unexpected continuation"
  end

  def default_label
    :text
  end

  def caption
    @caption
  end

  def render_preview(*)
    raise "unexpected dispatch"
  end
end
