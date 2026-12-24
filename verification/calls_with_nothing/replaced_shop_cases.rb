# frozen_string_literal: true

# `@x = first` and then `@x ||= new` (Replaced on main): the ways out between the two lines that
# leave the nil for a reader. In the form of bin/probe; the control prints a false HOLE, since its
# value is a stand-in.
B = "    @%s = Order.where(id: params[:id]).first\n    @%s ||= Order.new(picked)\n"
C = ->(w, body, more = "") { "class #{w.capitalize}Controller < ActionController::Base\n#{more}#{body}\n  private\n  def picked = params.require(:order).permit(:id)\n  def told_#{w} = @#{w}\nend\n".gsub("%s", w) }
FORMS = {
  "right, two lines" => ->(w) { C.(w, "  def create\n#{B}    told_%s\n  end\n") },
  "a rescue in the def" => ->(w) { C.(w, "  def create\n#{B}    head :ok\n  rescue ActionController::ParameterMissing\n    told_%s\n  end\n") },
  "an ensure in the def" => ->(w) { C.(w, "  def create\n#{B}    head :ok\n  ensure\n    told_%s\n  end\n") },
  "a begin around" => ->(w) { C.(w, "  def create\n    begin\n#{B}    rescue ActionController::ParameterMissing\n      1\n    end\n    told_%s\n  end\n") },
  "a caller that rescues" => ->(w) { C.(w, "  def create\n    fill_%s\n    head :ok\n  rescue ActionController::ParameterMissing\n    told_%s\n  end\n", "  private def fill_%s\n#{B}  end\n") },
  "an around action that rescues" => ->(w) { C.(w, "  def create\n#{B}    head :ok\n  end\n  def soft_%s\n    yield\n  rescue ActionController::ParameterMissing\n    told_%s\n  end\n", "  around_action :soft_%s\n") },
  "a throw" => ->(w) { C.(w, "  def create\n    catch(:none) { fill_%s }\n    told_%s\n  end\n", "  private def fill_%s\n    @%s = Order.where(id: params[:id]).first\n    @%s ||= (throw :none unless params[:order]; Order.new)\n  end\n") },
  "a next in a block" => ->(w) { C.(w, "  def create\n    1.times do\n      @%s = Order.where(id: params[:id]).first\n      next unless params[:order]\n      @%s ||= Order.new\n    end\n    told_%s\n  end\n") },
  "a return before" => ->(w) { C.(w, "  def create\n    fill_%s\n    told_%s\n  end\n", "  private def fill_%s\n    @%s = Order.where(id: params[:id]).first\n    return unless params[:order]\n    @%s ||= Order.new\n  end\n") },
}
W = FORMS.keys.each_index.map { "rp#{("a".ord + _1).chr}" }
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FORMS.values.zip(W).to_h { |f, w| ["app/controllers/#{w}_controller.rb", f.(w)] } }
CASES = FORMS.keys.zip(W).map { |n, w| [n, nil, n.start_with?("right") ? "Object" : "nil", "#{w.capitalize}Controller#told_#{w}"] }
