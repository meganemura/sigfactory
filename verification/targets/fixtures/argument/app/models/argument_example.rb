# frozen_string_literal: true

class ArgumentExample < ActiveRecord::Base
  self.table_name = "repos"

  def preview
    render_preview(:text, missing_title, later)
  end

  def later
    raise "unexpected later argument"
  end

  def render_preview(*)
    raise "unexpected dispatch"
  end
end
