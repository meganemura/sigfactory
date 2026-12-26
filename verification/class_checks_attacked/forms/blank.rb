# frozen_string_literal: true

SHOW = %w[gate_]
WRITE = {"app/models/gate_blank.rb" => "class GateBlank < BasicObject\n  def method_missing(*) = nil\n  def bring(row)\n    raise ::TypeError unless ::Customer === row\n    1\n  end\n  def drop(row)\n    raise ::TypeError if row.other\n    1\n  end\nend\n"}
RUNNER = +"GateBlank.new.bring(1); puts 'TAKES GateBlank#bring Integer'"
SHOW << "made_blank"
WRITE["app/models/made_blank.rb"] = "MadeBlank = Class.new(BasicObject) do\n  def method_missing(*) = nil\n\n  def bring(row)\n    raise ::TypeError unless ::Customer === row\n    1\n  end\nend\n"
RUNNER << "\nMadeBlank.new.bring(1); puts 'TAKES MadeBlank#bring Integer'"
