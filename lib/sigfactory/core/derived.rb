# frozen_string_literal: true
# Generated from Lean. Do not edit.

module SigfactoryDerivedCore
  Some = ::Data.define(:value)
  None = ::Data.define()
  Program = ::Data.define(:field_classes, :field_top_level)
  ClassDef = ::Data.define(:field_name, :field_superclass, :field_methods)
  MethodDef = ::Data.define(:field_name, :field_body)
  TyInt = ::Data.define()
  TyStr = ::Data.define()
  TyNil = ::Data.define()
  TyBool = ::Data.define()
  TySym = ::Data.define()
  TyNamed = ::Data.define(:field_c)
  TyUntyped = ::Data.define()
  ExprLit = ::Data.define(:field_t)
  ExprIvarRead = ::Data.define(:field_name)
  ExprIvarWrite = ::Data.define(:field_name, :field_rhs)
  ExprSeq = ::Data.define(:field_first, :field_second)
  ExprBranch = ::Data.define(:field_cond, :field_then_branch, :field_else_branch)
  ExprLoop = ::Data.define(:field_cond, :field_body)
  ExprCall = ::Data.define(:field_recv, :field_name, :field_args, :field_blk)
  ExprMixin = ::Data.define(:field_host, :field_mod)
  ExprSingletonDef = ::Data.define(:field_target, :field_name, :field_body)
  ExprSingletonCall = ::Data.define(:field_target, :field_name, :field_args)
  ExprConstAlias = ::Data.define(:field_name, :field_target)
  ExprAliasMethod = ::Data.define(:field_target, :field_new_name, :field_old_name)
  ExprExt = ::Data.define(:field_hyps, :field_recv, :field_args, :field_blk)
  ExprGiven = ::Data.define(:field_site, :field_ty, :field_inner)
  ExprHavocAt = ::Data.define(:field_host, :field_reason)
  ExprHavoc = ::Data.define(:field_reason)
  ChainRbsInteger = ::Data.define()
  ChainRbsString = ::Data.define()
  ChainRbsNil = ::Data.define()
  ChainRbsBool = ::Data.define()
  ChainRbsSymbol = ::Data.define()
  ChainRbsUntyped = ::Data.define()
  ChainRbsInst = ::Data.define(:field_c)
  ChainRbsUnion = ::Data.define(:field_a, :field_b)
  def self.pair(first, second)
    [first, second]
  end
  def self.string_eq(left, right)
    left == right
  end

  def self.program_used_hyps(p_1)
    v_2 = p_1.field_classes
    v_3 = 0
    v_4 = ::Array.new
    v_5 = self.list_flat_map_tr_go_at_program_used_hyps_spec_1(v_2, v_4)
    v_6 = p_1.field_top_level
    v_7 = self.list_flat_map_tr_go_at_program_used_hyps_spec_2(v_6, v_4)
    v_8 = v_5 + v_7
    v_8
  end

  def self.list_flat_map_tr_go_at_program_used_hyps_spec_1(a_1, a_2)
    case a_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = a_2
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = a_1.first
      tail_5 = a_1.drop(1)
      v_6 = head_4.field_methods
      v_7 = 0
      v_8 = ::Array.new
      v_9 = self.list_flat_map_tr_go_at_program_used_hyps_spec_0(v_6, v_8)
      v_10 = self.list_foldl_at_array_append_list_spec_0(nil, a_2, v_9)
      v_11 = self.list_flat_map_tr_go_at_program_used_hyps_spec_1(tail_5, v_10)
      v_11
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_flat_map_tr_go_at_program_used_hyps_spec_0(a_1, a_2)
    case a_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = a_2
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = a_1.first
      tail_5 = a_1.drop(1)
      v_6 = head_4.field_body
      v_7 = self.expr_used_hyps(v_6)
      v_8 = self.list_foldl_at_array_append_list_spec_0(nil, a_2, v_7)
      v_9 = self.list_flat_map_tr_go_at_program_used_hyps_spec_0(tail_5, v_8)
      v_9
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_used_hyps(x_1)
    block_2 = lambda do |e1_3, e2_4|
      v_5 = self.expr_used_hyps(e1_3)
      v_6 = self.expr_used_hyps(e2_4)
      v_7 = v_5 + v_6
      v_7
    end
    case x_1
    when ExprIvarWrite
      name_8 = x_1.field_name
      rhs_9 = x_1.field_rhs
      v_10 = self.expr_used_hyps(rhs_9)
      v_10
    when ExprSeq
      first_11 = x_1.field_first
      second_12 = x_1.field_second
      block_2.call(first_11, second_12)
    when ExprBranch
      cond_13 = x_1.field_cond
      then_branch_14 = x_1.field_then_branch
      else_branch_15 = x_1.field_else_branch
      v_16 = self.expr_used_hyps(cond_13)
      v_17 = self.expr_used_hyps(then_branch_14)
      v_18 = v_16 + v_17
      v_19 = self.expr_used_hyps(else_branch_15)
      v_20 = v_18 + v_19
      v_20
    when ExprLoop
      cond_21 = x_1.field_cond
      body_22 = x_1.field_body
      block_2.call(cond_21, body_22)
    when ExprCall
      recv_23 = x_1.field_recv
      name_24 = x_1.field_name
      args_25 = x_1.field_args
      blk_26 = x_1.field_blk
      v_27 = self.expr_opt_used_hyps(recv_23)
      v_28 = self.expr_list_used_hyps(args_25)
      v_29 = v_27 + v_28
      v_30 = self.expr_opt_used_hyps(blk_26)
      v_31 = v_29 + v_30
      v_31
    when ExprSingletonDef
      target_32 = x_1.field_target
      name_33 = x_1.field_name
      body_34 = x_1.field_body
      v_35 = self.expr_used_hyps(body_34)
      v_35
    when ExprSingletonCall
      target_36 = x_1.field_target
      name_37 = x_1.field_name
      args_38 = x_1.field_args
      v_39 = self.expr_list_used_hyps(args_38)
      v_39
    when ExprExt
      hyps_40 = x_1.field_hyps
      recv_41 = x_1.field_recv
      args_42 = x_1.field_args
      blk_43 = x_1.field_blk
      v_44 = self.expr_opt_used_hyps(recv_41)
      v_45 = hyps_40 + v_44
      v_46 = self.expr_list_used_hyps(args_42)
      v_47 = v_45 + v_46
      v_48 = self.expr_opt_used_hyps(blk_43)
      v_49 = v_47 + v_48
      v_49
    when ExprGiven
      site_50 = x_1.field_site
      ty_51 = x_1.field_ty
      inner_52 = x_1.field_inner
      v_53 = "H_checker_site"
      v_54 = self.expr_used_hyps(inner_52)
      v_55 = [v_53] + v_54
      v_55
    else
      v_56 = ::Array.new
      v_56
    end
  end

  def self.expr_opt_used_hyps(x_1)
    case x_1
    when None
      v_2 = ::Array.new
      v_2
    when Some
      val_3 = x_1.value
      v_4 = self.expr_used_hyps(val_3)
      v_4
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_list_used_hyps(x_1)
    case x_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_2 = ::Array.new
      v_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_3 = x_1.first
      tail_4 = x_1.drop(1)
      v_5 = self.expr_used_hyps(head_3)
      v_6 = self.expr_list_used_hyps(tail_4)
      v_7 = v_5 + v_6
      v_7
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_foldl_at_array_append_list_spec_0(v_1, x_2, x_3)
    case x_3
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      x_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = x_3.first
      tail_5 = x_3.drop(1)
      v_6 = x_2 + [head_4]
      v_7 = self.list_foldl_at_array_append_list_spec_0(v_1, v_6, tail_5)
      v_7
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_flat_map_tr_go_at_program_used_hyps_spec_2(a_1, a_2)
    case a_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = a_2
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = a_1.first
      tail_5 = a_1.drop(1)
      v_6 = self.expr_used_hyps(head_4)
      v_7 = self.list_foldl_at_array_append_list_spec_0(nil, a_2, v_6)
      v_8 = self.list_flat_map_tr_go_at_program_used_hyps_spec_2(tail_5, v_7)
      v_8
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.program_used_sites(p_1)
    v_2 = p_1.field_classes
    v_3 = 0
    v_4 = ::Array.new
    v_5 = self.list_flat_map_tr_go_at_program_used_sites_spec_1(v_2, v_4)
    v_6 = p_1.field_top_level
    v_7 = self.list_flat_map_tr_go_at_program_used_sites_spec_2(v_6, v_4)
    v_8 = v_5 + v_7
    v_8
  end

  def self.list_flat_map_tr_go_at_program_used_sites_spec_1(a_1, a_2)
    case a_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = a_2
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = a_1.first
      tail_5 = a_1.drop(1)
      v_6 = head_4.field_methods
      v_7 = 0
      v_8 = ::Array.new
      v_9 = self.list_flat_map_tr_go_at_program_used_sites_spec_0(v_6, v_8)
      v_10 = self.list_foldl_at_array_append_list_spec_0(nil, a_2, v_9)
      v_11 = self.list_flat_map_tr_go_at_program_used_sites_spec_1(tail_5, v_10)
      v_11
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_flat_map_tr_go_at_program_used_sites_spec_0(a_1, a_2)
    case a_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = a_2
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = a_1.first
      tail_5 = a_1.drop(1)
      v_6 = head_4.field_body
      v_7 = self.expr_used_sites(v_6)
      v_8 = self.list_foldl_at_array_append_list_spec_0(nil, a_2, v_7)
      v_9 = self.list_flat_map_tr_go_at_program_used_sites_spec_0(tail_5, v_8)
      v_9
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_used_sites(x_1)
    block_2 = lambda do |e1_3, e2_4|
      v_5 = self.expr_used_sites(e1_3)
      v_6 = self.expr_used_sites(e2_4)
      v_7 = v_5 + v_6
      v_7
    end
    case x_1
    when ExprIvarWrite
      name_8 = x_1.field_name
      rhs_9 = x_1.field_rhs
      v_10 = self.expr_used_sites(rhs_9)
      v_10
    when ExprSeq
      first_11 = x_1.field_first
      second_12 = x_1.field_second
      block_2.call(first_11, second_12)
    when ExprBranch
      cond_13 = x_1.field_cond
      then_branch_14 = x_1.field_then_branch
      else_branch_15 = x_1.field_else_branch
      v_16 = self.expr_used_sites(cond_13)
      v_17 = self.expr_used_sites(then_branch_14)
      v_18 = v_16 + v_17
      v_19 = self.expr_used_sites(else_branch_15)
      v_20 = v_18 + v_19
      v_20
    when ExprLoop
      cond_21 = x_1.field_cond
      body_22 = x_1.field_body
      block_2.call(cond_21, body_22)
    when ExprCall
      recv_23 = x_1.field_recv
      name_24 = x_1.field_name
      args_25 = x_1.field_args
      blk_26 = x_1.field_blk
      v_27 = self.expr_opt_used_sites(recv_23)
      v_28 = self.expr_list_used_sites(args_25)
      v_29 = v_27 + v_28
      v_30 = self.expr_opt_used_sites(blk_26)
      v_31 = v_29 + v_30
      v_31
    when ExprSingletonDef
      target_32 = x_1.field_target
      name_33 = x_1.field_name
      body_34 = x_1.field_body
      v_35 = self.expr_used_sites(body_34)
      v_35
    when ExprSingletonCall
      target_36 = x_1.field_target
      name_37 = x_1.field_name
      args_38 = x_1.field_args
      v_39 = self.expr_list_used_sites(args_38)
      v_39
    when ExprExt
      hyps_40 = x_1.field_hyps
      recv_41 = x_1.field_recv
      args_42 = x_1.field_args
      blk_43 = x_1.field_blk
      v_44 = self.expr_opt_used_sites(recv_41)
      v_45 = self.expr_list_used_sites(args_42)
      v_46 = v_44 + v_45
      v_47 = self.expr_opt_used_sites(blk_43)
      v_48 = v_46 + v_47
      v_48
    when ExprGiven
      site_49 = x_1.field_site
      ty_50 = x_1.field_ty
      inner_51 = x_1.field_inner
      v_52 = self.expr_used_sites(inner_51)
      v_53 = [site_49] + v_52
      v_53
    else
      v_54 = ::Array.new
      v_54
    end
  end

  def self.expr_opt_used_sites(x_1)
    case x_1
    when None
      v_2 = ::Array.new
      v_2
    when Some
      val_3 = x_1.value
      v_4 = self.expr_used_sites(val_3)
      v_4
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_list_used_sites(x_1)
    case x_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_2 = ::Array.new
      v_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_3 = x_1.first
      tail_4 = x_1.drop(1)
      v_5 = self.expr_used_sites(head_3)
      v_6 = self.expr_list_used_sites(tail_4)
      v_7 = v_5 + v_6
      v_7
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_flat_map_tr_go_at_program_used_sites_spec_2(a_1, a_2)
    case a_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = a_2
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = a_1.first
      tail_5 = a_1.drop(1)
      v_6 = self.expr_used_sites(head_4)
      v_7 = self.list_foldl_at_array_append_list_spec_0(nil, a_2, v_6)
      v_8 = self.list_flat_map_tr_go_at_program_used_sites_spec_2(tail_5, v_7)
      v_8
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_same_arms(left_1, right_2)
    v_3 = self.list_all_at_expr_hyps_in_spec_1(right_2, left_1)
    case v_3
    when false
      v_3
    when true
      v_4 = self.list_all_at_expr_hyps_in_spec_1(left_1, right_2)
      v_4
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_expr_hyps_in_spec_1(v_1, x_2)
    case x_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = true
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = x_2.first
      tail_5 = x_2.drop(1)
      v_6 = self.list_elem_at_expr_hyps_in_spec_0(head_4, v_1)
      case v_6
      when false
        v_6
      when true
        v_7 = self.list_all_at_expr_hyps_in_spec_1(v_1, tail_5)
        v_7
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_elem_at_expr_hyps_in_spec_0(a_1, x_2)
    case x_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = false
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = x_2.first
      tail_5 = x_2.drop(1)
      v_6 = string_eq(a_1, head_4)
      v_7 = v_6
      case v_7
      when false
        v_8 = self.list_elem_at_expr_hyps_in_spec_0(a_1, tail_5)
        v_8
      when true
        v_7
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_write_library(gamma_1, key_2, ty_3, e_4)
    v_5 = self.chain_library_type(gamma_1, key_2, ty_3, e_4)
    case v_5
    when None
      v_6 = None.new
      v_7 = self.chain_emit(v_6)
      v_7
    when Some
      val_8 = v_5.value
      v_9 = self.chain_of_ty(val_8)
      v_10 = Some.new(v_9)
      v_11 = self.chain_emit(v_10)
      v_11
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_library_type(gamma_1, key_2, ty_3, x_4)
    case x_4
    when ExprExt
      hyps_5 = x_4.field_hyps
      recv_6 = x_4.field_recv
      args_7 = x_4.field_args
      blk_8 = x_4.field_blk
      case hyps_5
      when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
        head_9 = hyps_5.first
        tail_10 = hyps_5.drop(1)
        case tail_10
        when ->(xs) { xs.is_a?(::Array) && xs.empty? }
          v_11 = ""
          v_12 = string_eq(key_2, v_11)
          v_13 = v_12
          case v_13
          when false
            v_14 = self.chain_result_key(key_2)
            v_15 = string_eq(head_9, v_14)
            v_16 = v_15
            case v_16
            when false
              v_17 = None.new
              v_17
            when true
              v_18 = self.list_elem_at_expr_hyps_in_spec_0(v_14, gamma_1)
              case v_18
              when false
                v_19 = None.new
                v_19
              when true
                v_20 = Some.new(ty_3)
                v_20
              else
                ::Kernel.raise ::ArgumentError, "invalid constructor"
              end
            else
              ::Kernel.raise ::ArgumentError, "invalid constructor"
            end
          when true
            v_21 = None.new
            v_21
          else
            ::Kernel.raise ::ArgumentError, "invalid constructor"
          end
        else
          v_22 = None.new
          v_22
        end
      else
        v_23 = None.new
        v_23
      end
    else
      v_24 = None.new
      v_24
    end
  end

  def self.chain_result_key(key_1)
    v_2 = "H_result:"
    v_3 = v_2 + key_1
    v_3
  end

  def self.chain_of_ty(x_1)
    case x_1
    when TyInt
      v_2 = ChainRbsInteger.new()
      v_2
    when TyStr
      v_3 = ChainRbsString.new()
      v_3
    when TyNil
      v_4 = ChainRbsNil.new()
      v_4
    when TyBool
      v_5 = ChainRbsBool.new()
      v_5
    when TySym
      v_6 = ChainRbsSymbol.new()
      v_6
    when TyNamed
      c_7 = x_1.field_c
      v_8 = ChainRbsInst.new(c_7)
      v_8
    when TyUntyped
      v_9 = ChainRbsUntyped.new()
      v_9
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_emit(x_1)
    case x_1
    when None
      v_2 = None.new
      v_2
    when Some
      val_3 = x_1.value
      v_4 = self.chain_rbs_resolved(val_3)
      case v_4
      when false
        v_5 = None.new
        v_5
      when true
        v_6 = self.chain_rbs_render(val_3)
        v_7 = Some.new(v_6)
        v_7
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_rbs_resolved(x_1)
    case x_1
    when ChainRbsInst
      c_2 = x_1.field_c
      v_3 = "Float"
      v_4 = string_eq(c_2, v_3)
      v_5 = v_4
      case v_5
      when false
        v_6 = "Regexp"
        v_7 = string_eq(c_2, v_6)
        v_8 = v_7
        v_8
      when true
        v_5
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ChainRbsUntyped
      v_9 = false
      v_9
    when ChainRbsUnion
      a_10 = x_1.field_a
      b_11 = x_1.field_b
      v_12 = self.chain_rbs_resolved(a_10)
      case v_12
      when false
        v_12
      when true
        v_13 = self.chain_rbs_resolved(b_11)
        v_13
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      v_14 = true
      v_14
    end
  end

  def self.chain_rbs_render(x_1)
    case x_1
    when ChainRbsInteger
      v_2 = "::Integer"
      v_2
    when ChainRbsString
      v_3 = "::String"
      v_3
    when ChainRbsNil
      v_4 = "nil"
      v_4
    when ChainRbsBool
      v_5 = "bool"
      v_5
    when ChainRbsSymbol
      v_6 = "::Symbol"
      v_6
    when ChainRbsUntyped
      v_7 = "untyped"
      v_7
    when ChainRbsInst
      c_8 = x_1.field_c
      v_9 = "::"
      v_10 = v_9 + c_8
      v_10
    when ChainRbsUnion
      a_11 = x_1.field_a
      b_12 = x_1.field_b
      v_13 = self.chain_rbs_render(a_11)
      v_14 = " | "
      v_15 = v_13 + v_14
      v_16 = self.chain_rbs_render(b_12)
      v_17 = v_15 + v_16
      v_17
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_write_argument(es_1)
    v_2 = self.chain_derive_argument(es_1)
    v_3 = self.chain_emit(v_2)
    v_3
  end

  def self.chain_derive_argument(x_1)
    case x_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_2 = None.new
      v_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_3 = x_1.first
      tail_4 = x_1.drop(1)
      v_5 = self.sigfactory_core_ruby_check_literal_expr_ty(head_3)
      case v_5
      when None
        v_6 = None.new
        v_6
      when Some
        val_7 = v_5.value
        v_8 = self.chain_agree_args(val_7, tail_4)
        case v_8
        when false
          v_9 = None.new
          v_9
        when true
          v_10 = self.chain_of_ty(val_7)
          v_11 = Some.new(v_10)
          v_11
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.sigfactory_core_ruby_check_literal_expr_ty(x_1)
    case x_1
    when ExprLit
      t_2 = x_1.field_t
      case t_2
      when TyNamed
        c_3 = t_2.field_c
        v_4 = "unknown"
        v_5 = string_eq(c_3, v_4)
        v_6 = v_5
        case v_6
        when false
          v_7 = Some.new(t_2)
          v_7
        when true
          v_8 = None.new
          v_8
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        v_9 = Some.new(t_2)
        v_9
      end
    when ExprSeq
      first_10 = x_1.field_first
      second_11 = x_1.field_second
      v_12 = self.sigfactory_core_ruby_check_literal_expr_ty(second_11)
      v_12
    else
      v_13 = None.new
      v_13
    end
  end

  def self.chain_agree_args(t_1, x_2)
    case x_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = true
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = x_2.first
      tail_5 = x_2.drop(1)
      v_6 = self.sigfactory_core_ruby_check_literal_expr_ty(head_4)
      v_7 = Some.new(t_1)
      v_8 = self.inst_beq_option_beq_at_chain_agree_args_spec_0(v_6, v_7)
      case v_8
      when false
        v_8
      when true
        v_9 = self.chain_agree_args(t_1, tail_5)
        v_9
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.inst_beq_option_beq_at_chain_agree_args_spec_0(x_1, x_2)
    case x_1
    when None
      case x_2
      when None
        v_3 = true
        v_3
      when Some
        val_4 = x_2.value
        v_5 = false
        v_5
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when Some
      val_6 = x_1.value
      case x_2
      when None
        v_7 = false
        v_7
      when Some
        val_8 = x_2.value
        v_9 = self.inst_decidable_eq_ty(val_6, val_8)
        v_10 = v_9
        v_10
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.inst_decidable_eq_ty(x_1, x_2)
    v_3 = self.inst_decidable_eq_ty_dec_eq(x_1, x_2)
    v_3
  end

  def self.inst_decidable_eq_ty_dec_eq(x_1, x_2)
    case x_1
    when TyInt
      case x_2
      when TyInt
        v_3 = true
        v_4 = v_3
        v_4
      when TyStr
        v_5 = false
        v_6 = v_5
        v_6
      when TyNil
        v_7 = false
        v_8 = v_7
        v_8
      when TyBool
        v_9 = false
        v_10 = v_9
        v_10
      when TySym
        v_11 = false
        v_12 = v_11
        v_12
      when TyNamed
        c_13 = x_2.field_c
        v_14 = false
        v_15 = v_14
        v_15
      when TyUntyped
        v_16 = false
        v_17 = v_16
        v_17
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when TyStr
      case x_2
      when TyStr
        v_18 = true
        v_19 = v_18
        v_19
      else
        v_20 = false
        v_21 = v_20
        v_21
      end
    when TyNil
      case x_2
      when TyNil
        v_22 = true
        v_23 = v_22
        v_23
      else
        v_24 = false
        v_25 = v_24
        v_25
      end
    when TyBool
      case x_2
      when TyBool
        v_26 = true
        v_27 = v_26
        v_27
      else
        v_28 = false
        v_29 = v_28
        v_29
      end
    when TySym
      case x_2
      when TySym
        v_30 = true
        v_31 = v_30
        v_31
      else
        v_32 = false
        v_33 = v_32
        v_33
      end
    when TyNamed
      c_34 = x_1.field_c
      case x_2
      when TyNamed
        c_35 = x_2.field_c
        v_36 = string_eq(c_34, c_35)
        v_37 = v_36
        v_38 = v_37
        v_38
      else
        v_39 = false
        v_40 = v_39
        v_40
      end
    when TyUntyped
      case x_2
      when TyUntyped
        v_41 = true
        v_42 = v_41
        v_42
      else
        v_43 = false
        v_44 = v_43
        v_44
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_dispatch(rule_1, gamma_2, reach_3, sub_4, p_5, owner_6, item_7)
    v_8 = "read"
    v_9 = string_eq(rule_1, v_8)
    v_10 = v_9
    case v_10
    when false
      v_11 = "ivar"
      v_12 = string_eq(rule_1, v_11)
      v_13 = v_12
      case v_13
      when false
        v_14 = "result"
        v_15 = string_eq(rule_1, v_14)
        v_16 = v_15
        case v_16
        when false
          v_17 = None.new
          v_17
        when true
          v_18 = self.chain_value_rules()
          v_19 = ->(arg_0) { self.chain_choose_value(v_18, arg_0) }
          v_20 = self.chain_derive_result(gamma_2, v_19, reach_3, sub_4, p_5, owner_6, item_7)
          v_21 = self.chain_emit(v_20)
          v_21
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      when true
        v_22 = self.chain_value_rules()
        v_23 = ->(arg_0) { self.chain_choose_value(v_22, arg_0) }
        v_24 = self.chain_derive_ivar(gamma_2, v_23, reach_3, sub_4, p_5, owner_6, item_7)
        v_25 = self.chain_emit(v_24)
        v_25
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when true
      v_26 = self.chain_derive_read(gamma_2, reach_3, sub_4, p_5, owner_6, item_7)
      v_27 = self.chain_emit(v_26)
      v_27
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_derive_read(gamma_1, reach_2, sub_3, p_4, owner_5, item_6)
    v_7 = self.chain_read_key(owner_5, item_6)
    v_8 = self.list_elem_at_expr_hyps_in_spec_0(v_7, gamma_1)
    case v_8
    when false
      v_9 = None.new
      v_9
    when true
      v_10 = self.chain_value_rules()
      v_11 = ->(arg_0) { self.chain_choose_value(v_10, arg_0) }
      v_12 = self.infer_ivar_type(gamma_1, v_11, reach_2, sub_3, p_4, owner_5, item_6)
      case v_12
      when None
        v_13 = None.new
        v_13
      when Some
        val_14 = v_12.value
        v_15 = self.program_writes_reachable(reach_2, owner_5, item_6, p_4)
        v_16 = self.map_option(nil, nil, v_11, v_15)
        case v_16
        when Some
          val_17 = v_16.value
          case val_17
          when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
            head_18 = val_17.first
            tail_19 = val_17.drop(1)
            v_20 = self.chain_of_union(val_17)
            v_21 = Some.new(v_20)
            v_21
          else
            v_22 = None.new
            v_22
          end
        else
          v_23 = None.new
          v_23
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_read_key(owner_1, item_2)
    v_3 = "H_read_from_write:"
    v_4 = v_3 + owner_1
    v_5 = ":"
    v_6 = v_4 + v_5
    v_7 = v_6 + item_2
    v_7
  end

  def self.chain_value_rules()
    v_1 = ->(arg_0) { self.sigfactory_core_ruby_check_literal_expr_ty(arg_0) }
    v_2 = ->(arg_0) { self.chain_assignment_value(v_1, arg_0) }
    v_3 = ->(arg_0) { self.chain_common_branch(v_1, arg_0) }
    v_4 = ->(arg_0) { self.chain_immediate_read(v_1, arg_0) }
    v_5 = ::Array.new
    v_6 = [v_4] + v_5
    v_7 = [v_3] + v_6
    v_8 = [v_2] + v_7
    v_9 = [v_1] + v_8
    v_9
  end

  def self.chain_assignment_value(child_1, x_2)
    case x_2
    when ExprIvarWrite
      name_3 = x_2.field_name
      rhs_4 = x_2.field_rhs
      v_5 = child_1.call(rhs_4)
      v_5
    else
      v_6 = None.new
      v_6
    end
  end

  def self.chain_common_branch(child_1, x_2)
    case x_2
    when ExprBranch
      cond_3 = x_2.field_cond
      then_branch_4 = x_2.field_then_branch
      else_branch_5 = x_2.field_else_branch
      v_6 = child_1.call(then_branch_4)
      v_7 = child_1.call(else_branch_5)
      v_8 = self.chain_same_value(v_6, v_7)
      v_8
    else
      v_9 = None.new
      v_9
    end
  end

  def self.chain_same_value(x_1, x_2)
    case x_1
    when Some
      val_3 = x_1.value
      case x_2
      when Some
        val_4 = x_2.value
        v_5 = self.inst_decidable_eq_ty(val_3, val_4)
        v_6 = v_5
        case v_6
        when false
          v_7 = None.new
          v_7
        when true
          x_1
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        v_8 = None.new
        v_8
      end
    else
      v_9 = None.new
      v_9
    end
  end

  def self.chain_immediate_read(child_1, x_2)
    case x_2
    when ExprSeq
      first_3 = x_2.field_first
      second_4 = x_2.field_second
      case first_3
      when ExprIvarWrite
        name_5 = first_3.field_name
        rhs_6 = first_3.field_rhs
        case second_4
        when ExprIvarRead
          name_7 = second_4.field_name
          v_8 = string_eq(name_5, name_7)
          v_9 = v_8
          case v_9
          when false
            v_10 = None.new
            v_10
          when true
            v_11 = child_1.call(rhs_6)
            v_11
          else
            ::Kernel.raise ::ArgumentError, "invalid constructor"
          end
        else
          v_12 = None.new
          v_12
        end
      else
        v_13 = None.new
        v_13
      end
    else
      v_14 = None.new
      v_14
    end
  end

  def self.chain_choose_value(x_1, x_2)
    case x_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = None.new
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = x_1.first
      tail_5 = x_1.drop(1)
      v_6 = head_4.call(x_2)
      case v_6
      when None
        v_7 = self.chain_choose_value(tail_5, x_2)
        v_7
      when Some
        val_8 = v_6.value
        v_6
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.infer_ivar_type(v_1, expr_ty_2, reach_3, sub_4, p_5, c_6, x_7)
    v_8 = self.program_has_havoc(p_5)
    case v_8
    when false
      v_9 = self.program_hyps_in(v_1, p_5)
      case v_9
      when false
        v_10 = None.new
        v_10
      when true
        v_11 = "Class"
        v_12 = string_eq(c_6, v_11)
        v_13 = v_12
        case v_13
        when false
          v_14 = self.program_reach_closed(reach_3, sub_4, c_6, p_5)
          case v_14
          when false
            v_15 = None.new
            v_15
          when true
            v_16 = ->(arg_0) { self.expr_ty_with_given(expr_ty_2, arg_0) }
            v_17 = self.program_writes_reachable(reach_3, c_6, x_7, p_5)
            v_18 = self.map_option(nil, nil, v_16, v_17)
            case v_18
            when None
              v_18
            when Some
              val_19 = v_18.value
              v_20 = TyNil.new()
              v_21 = [v_20] + val_19
              v_22 = Some.new(v_21)
              v_22
            else
              ::Kernel.raise ::ArgumentError, "invalid constructor"
            end
          else
            ::Kernel.raise ::ArgumentError, "invalid constructor"
          end
        when true
          v_23 = None.new
          v_23
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when true
      v_24 = None.new
      v_24
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.program_has_havoc(p_1)
    v_2 = p_1.field_classes
    v_3 = self.list_any_at_program_has_havoc_spec_1(v_2)
    case v_3
    when false
      v_4 = p_1.field_top_level
      v_5 = self.list_any_at_program_has_havoc_spec_2(v_4)
      v_5
    when true
      v_3
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_any_at_program_has_havoc_spec_1(x_1)
    case x_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_2 = false
      v_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_3 = x_1.first
      tail_4 = x_1.drop(1)
      v_5 = head_3.field_methods
      v_6 = self.list_any_at_program_has_havoc_spec_0(v_5)
      case v_6
      when false
        v_7 = self.list_any_at_program_has_havoc_spec_1(tail_4)
        v_7
      when true
        v_6
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_any_at_program_has_havoc_spec_0(x_1)
    case x_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_2 = false
      v_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_3 = x_1.first
      tail_4 = x_1.drop(1)
      v_5 = head_3.field_body
      v_6 = self.expr_has_havoc(v_5)
      case v_6
      when false
        v_7 = self.list_any_at_program_has_havoc_spec_0(tail_4)
        v_7
      when true
        v_6
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_has_havoc(x_1)
    block_2 = lambda do |e1_3, e2_4|
      v_5 = self.expr_has_havoc(e1_3)
      case v_5
      when false
        v_6 = self.expr_has_havoc(e2_4)
        v_6
      when true
        v_5
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    end
    case x_1
    when ExprIvarWrite
      name_7 = x_1.field_name
      rhs_8 = x_1.field_rhs
      v_9 = self.expr_has_havoc(rhs_8)
      v_9
    when ExprSeq
      first_10 = x_1.field_first
      second_11 = x_1.field_second
      block_2.call(first_10, second_11)
    when ExprBranch
      cond_12 = x_1.field_cond
      then_branch_13 = x_1.field_then_branch
      else_branch_14 = x_1.field_else_branch
      v_15 = self.expr_has_havoc(cond_12)
      case v_15
      when false
        v_16 = self.expr_has_havoc(then_branch_13)
        case v_16
        when false
          v_17 = self.expr_has_havoc(else_branch_14)
          v_17
        when true
          v_16
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      when true
        v_15
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprLoop
      cond_18 = x_1.field_cond
      body_19 = x_1.field_body
      block_2.call(cond_18, body_19)
    when ExprCall
      recv_20 = x_1.field_recv
      name_21 = x_1.field_name
      args_22 = x_1.field_args
      blk_23 = x_1.field_blk
      v_24 = self.expr_opt_has_havoc(recv_20)
      case v_24
      when false
        v_25 = self.expr_list_has_havoc(args_22)
        case v_25
        when false
          v_26 = self.expr_opt_has_havoc(blk_23)
          v_26
        when true
          v_25
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      when true
        v_24
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprSingletonDef
      target_27 = x_1.field_target
      name_28 = x_1.field_name
      body_29 = x_1.field_body
      v_30 = self.expr_has_havoc(body_29)
      v_30
    when ExprSingletonCall
      target_31 = x_1.field_target
      name_32 = x_1.field_name
      args_33 = x_1.field_args
      v_34 = self.expr_list_has_havoc(args_33)
      v_34
    when ExprExt
      hyps_35 = x_1.field_hyps
      recv_36 = x_1.field_recv
      args_37 = x_1.field_args
      blk_38 = x_1.field_blk
      v_39 = self.expr_opt_has_havoc(recv_36)
      case v_39
      when false
        v_40 = self.expr_list_has_havoc(args_37)
        case v_40
        when false
          v_41 = self.expr_opt_has_havoc(blk_38)
          v_41
        when true
          v_40
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      when true
        v_39
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprGiven
      site_42 = x_1.field_site
      ty_43 = x_1.field_ty
      inner_44 = x_1.field_inner
      v_45 = self.expr_has_havoc(inner_44)
      v_45
    when ExprHavoc
      reason_46 = x_1.field_reason
      v_47 = true
      v_47
    else
      v_48 = false
      v_48
    end
  end

  def self.expr_opt_has_havoc(x_1)
    case x_1
    when None
      v_2 = false
      v_2
    when Some
      val_3 = x_1.value
      v_4 = self.expr_has_havoc(val_3)
      v_4
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_list_has_havoc(x_1)
    case x_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_2 = false
      v_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_3 = x_1.first
      tail_4 = x_1.drop(1)
      v_5 = self.expr_has_havoc(head_3)
      case v_5
      when false
        v_6 = self.expr_list_has_havoc(tail_4)
        v_6
      when true
        v_5
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_any_at_program_has_havoc_spec_2(x_1)
    case x_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_2 = false
      v_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_3 = x_1.first
      tail_4 = x_1.drop(1)
      v_5 = self.expr_has_havoc(head_3)
      case v_5
      when false
        v_6 = self.list_any_at_program_has_havoc_spec_2(tail_4)
        v_6
      when true
        v_5
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.program_hyps_in(v_1, p_2)
    v_3 = p_2.field_classes
    v_4 = self.list_all_at_program_hyps_in_spec_1(v_1, v_3)
    case v_4
    when false
      v_4
    when true
      v_5 = p_2.field_top_level
      v_6 = self.list_all_at_program_hyps_in_spec_2(v_1, v_5)
      v_6
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_program_hyps_in_spec_1(v_1, x_2)
    case x_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = true
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = x_2.first
      tail_5 = x_2.drop(1)
      v_6 = head_4.field_methods
      v_7 = self.list_all_at_program_hyps_in_spec_0(v_1, v_6)
      case v_7
      when false
        v_7
      when true
        v_8 = self.list_all_at_program_hyps_in_spec_1(v_1, tail_5)
        v_8
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_program_hyps_in_spec_0(v_1, x_2)
    case x_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = true
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = x_2.first
      tail_5 = x_2.drop(1)
      v_6 = head_4.field_body
      v_7 = self.expr_hyps_in(v_1, v_6)
      case v_7
      when false
        v_7
      when true
        v_8 = self.list_all_at_program_hyps_in_spec_0(v_1, tail_5)
        v_8
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_hyps_in(v_1, x_2)
    block_3 = lambda do |e1_4, e2_5|
      v_6 = self.expr_hyps_in(v_1, e1_4)
      case v_6
      when false
        v_6
      when true
        v_7 = self.expr_hyps_in(v_1, e2_5)
        v_7
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    end
    case x_2
    when ExprIvarWrite
      name_8 = x_2.field_name
      rhs_9 = x_2.field_rhs
      v_10 = self.expr_hyps_in(v_1, rhs_9)
      v_10
    when ExprSeq
      first_11 = x_2.field_first
      second_12 = x_2.field_second
      block_3.call(first_11, second_12)
    when ExprBranch
      cond_13 = x_2.field_cond
      then_branch_14 = x_2.field_then_branch
      else_branch_15 = x_2.field_else_branch
      v_16 = self.expr_hyps_in(v_1, cond_13)
      case v_16
      when false
        v_16
      when true
        v_17 = self.expr_hyps_in(v_1, then_branch_14)
        case v_17
        when false
          v_17
        when true
          v_18 = self.expr_hyps_in(v_1, else_branch_15)
          v_18
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprLoop
      cond_19 = x_2.field_cond
      body_20 = x_2.field_body
      block_3.call(cond_19, body_20)
    when ExprCall
      recv_21 = x_2.field_recv
      name_22 = x_2.field_name
      args_23 = x_2.field_args
      blk_24 = x_2.field_blk
      v_25 = self.expr_opt_hyps_in(v_1, recv_21)
      case v_25
      when false
        v_25
      when true
        v_26 = self.expr_list_hyps_in(v_1, args_23)
        case v_26
        when false
          v_26
        when true
          v_27 = self.expr_opt_hyps_in(v_1, blk_24)
          v_27
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprSingletonDef
      target_28 = x_2.field_target
      name_29 = x_2.field_name
      body_30 = x_2.field_body
      v_31 = self.expr_hyps_in(v_1, body_30)
      v_31
    when ExprSingletonCall
      target_32 = x_2.field_target
      name_33 = x_2.field_name
      args_34 = x_2.field_args
      v_35 = self.expr_list_hyps_in(v_1, args_34)
      v_35
    when ExprExt
      hyps_36 = x_2.field_hyps
      recv_37 = x_2.field_recv
      args_38 = x_2.field_args
      blk_39 = x_2.field_blk
      v_40 = self.list_all_at_expr_hyps_in_spec_1(v_1, hyps_36)
      case v_40
      when false
        v_40
      when true
        v_41 = self.expr_opt_hyps_in(v_1, recv_37)
        case v_41
        when false
          v_41
        when true
          v_42 = self.expr_list_hyps_in(v_1, args_38)
          case v_42
          when false
            v_42
          when true
            v_43 = self.expr_opt_hyps_in(v_1, blk_39)
            v_43
          else
            ::Kernel.raise ::ArgumentError, "invalid constructor"
          end
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprGiven
      site_44 = x_2.field_site
      ty_45 = x_2.field_ty
      inner_46 = x_2.field_inner
      v_47 = "H_checker_site"
      v_48 = self.list_elem_at_expr_hyps_in_spec_0(v_47, v_1)
      case v_48
      when false
        v_48
      when true
        v_49 = self.expr_hyps_in(v_1, inner_46)
        v_49
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      v_50 = true
      v_50
    end
  end

  def self.expr_opt_hyps_in(v_1, x_2)
    case x_2
    when None
      v_3 = true
      v_3
    when Some
      val_4 = x_2.value
      v_5 = self.expr_hyps_in(v_1, val_4)
      v_5
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_list_hyps_in(v_1, x_2)
    case x_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = true
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = x_2.first
      tail_5 = x_2.drop(1)
      v_6 = self.expr_hyps_in(v_1, head_4)
      case v_6
      when false
        v_6
      when true
        v_7 = self.expr_list_hyps_in(v_1, tail_5)
        v_7
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_program_hyps_in_spec_2(v_1, x_2)
    case x_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_3 = true
      v_3
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_4 = x_2.first
      tail_5 = x_2.drop(1)
      v_6 = self.expr_hyps_in(v_1, head_4)
      case v_6
      when false
        v_6
      when true
        v_7 = self.list_all_at_program_hyps_in_spec_2(v_1, tail_5)
        v_7
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.program_reach_closed(reach_1, sub_2, c_3, p_4)
    v_5 = reach_1.call(c_3, c_3)
    case v_5
    when false
      v_5
    when true
      v_6 = sub_2.call(c_3, c_3)
      case v_6
      when false
        v_6
      when true
        v_7 = "Class"
        v_8 = sub_2.call(c_3, v_7)
        case v_8
        when false
          v_9 = "Object"
          v_10 = reach_1.call(c_3, v_9)
          case v_10
          when false
            v_10
          when true
            v_11 = "Kernel"
            v_12 = reach_1.call(c_3, v_11)
            case v_12
            when false
              v_12
            when true
              v_13 = "BasicObject"
              v_14 = reach_1.call(c_3, v_13)
              case v_14
              when false
                v_14
              when true
                v_15 = p_4.field_classes
                v_16 = self.list_all_at_program_reach_closed_spec_1(reach_1, sub_2, c_3, v_14, v_15)
                case v_16
                when false
                  v_16
                when true
                  v_17 = p_4.field_top_level
                  v_18 = self.list_all_at_program_reach_closed_spec_2(reach_1, sub_2, c_3, v_17)
                  v_18
                else
                  ::Kernel.raise ::ArgumentError, "invalid constructor"
                end
              else
                ::Kernel.raise ::ArgumentError, "invalid constructor"
              end
            else
              ::Kernel.raise ::ArgumentError, "invalid constructor"
            end
          else
            ::Kernel.raise ::ArgumentError, "invalid constructor"
          end
        when true
          v_19 = false
          v_19
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_program_reach_closed_spec_1(reach_1, sub_2, c_3, v_4, x_5)
    case x_5
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_6 = true
      v_6
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_7 = x_5.first
      tail_8 = x_5.drop(1)
      block_9 = lambda do ||
        v_10 = head_7.field_methods
        v_11 = self.list_all_at_program_reach_closed_spec_0(reach_1, sub_2, c_3, v_10)
        case v_11
        when false
          v_11
        when true
          v_12 = self.list_all_at_program_reach_closed_spec_1(reach_1, sub_2, c_3, v_4, tail_8)
          v_12
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      end
      block_13 = lambda do |v_14|
        v_15 = head_7.field_superclass
        case v_15
        when None
          block_9.call()
        when Some
          val_16 = v_15.value
          block_17 = lambda do ||
            v_18 = sub_2.call(c_3, val_16)
            case v_18
            when false
              block_9.call()
            when true
              v_19 = head_7.field_name
              v_20 = sub_2.call(c_3, v_19)
              case v_20
              when false
                v_20
              when true
                block_9.call()
              else
                ::Kernel.raise ::ArgumentError, "invalid constructor"
              end
            else
              ::Kernel.raise ::ArgumentError, "invalid constructor"
            end
          end
          block_21 = lambda do ||
            v_22 = reach_1.call(c_3, val_16)
            case v_22
            when false
              v_22
            when true
              block_17.call()
            else
              ::Kernel.raise ::ArgumentError, "invalid constructor"
            end
          end
          v_23 = head_7.field_name
          v_24 = reach_1.call(c_3, v_23)
          case v_24
          when false
            case v_14
            when false
              block_21.call()
            when true
              block_17.call()
            else
              ::Kernel.raise ::ArgumentError, "invalid constructor"
            end
          when true
            block_21.call()
          else
            ::Kernel.raise ::ArgumentError, "invalid constructor"
          end
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      end
      block_25 = lambda do ||
        v_26 = head_7.field_name
        v_27 = reach_1.call(c_3, v_26)
        case v_27
        when false
          v_27
        when true
          block_13.call(v_27)
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      end
      v_28 = head_7.field_name
      v_29 = sub_2.call(c_3, v_28)
      case v_29
      when false
        case v_4
        when false
          block_25.call()
        when true
          block_13.call(v_4)
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      when true
        block_25.call()
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_program_reach_closed_spec_0(reach_1, sub_2, c_3, x_4)
    case x_4
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_5 = true
      v_5
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_6 = x_4.first
      tail_7 = x_4.drop(1)
      v_8 = head_6.field_body
      v_9 = self.expr_mixins_closed(reach_1, sub_2, c_3, v_8)
      case v_9
      when false
        v_9
      when true
        v_10 = self.list_all_at_program_reach_closed_spec_0(reach_1, sub_2, c_3, tail_7)
        v_10
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_mixins_closed(reach_1, sub_2, c_3, x_4)
    block_5 = lambda do |e1_6, e2_7|
      v_8 = self.expr_mixins_closed(reach_1, sub_2, c_3, e1_6)
      case v_8
      when false
        v_8
      when true
        v_9 = self.expr_mixins_closed(reach_1, sub_2, c_3, e2_7)
        v_9
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    end
    case x_4
    when ExprIvarWrite
      name_10 = x_4.field_name
      rhs_11 = x_4.field_rhs
      v_12 = self.expr_mixins_closed(reach_1, sub_2, c_3, rhs_11)
      v_12
    when ExprSeq
      first_13 = x_4.field_first
      second_14 = x_4.field_second
      block_5.call(first_13, second_14)
    when ExprBranch
      cond_15 = x_4.field_cond
      then_branch_16 = x_4.field_then_branch
      else_branch_17 = x_4.field_else_branch
      v_18 = self.expr_mixins_closed(reach_1, sub_2, c_3, cond_15)
      case v_18
      when false
        v_18
      when true
        v_19 = self.expr_mixins_closed(reach_1, sub_2, c_3, then_branch_16)
        case v_19
        when false
          v_19
        when true
          v_20 = self.expr_mixins_closed(reach_1, sub_2, c_3, else_branch_17)
          v_20
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprLoop
      cond_21 = x_4.field_cond
      body_22 = x_4.field_body
      block_5.call(cond_21, body_22)
    when ExprCall
      recv_23 = x_4.field_recv
      name_24 = x_4.field_name
      args_25 = x_4.field_args
      blk_26 = x_4.field_blk
      v_27 = self.expr_opt_mixins_closed(reach_1, sub_2, c_3, recv_23)
      case v_27
      when false
        v_27
      when true
        v_28 = self.expr_list_mixins_closed(reach_1, sub_2, c_3, args_25)
        case v_28
        when false
          v_28
        when true
          v_29 = self.expr_opt_mixins_closed(reach_1, sub_2, c_3, blk_26)
          v_29
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprMixin
      host_30 = x_4.field_host
      mod_31 = x_4.field_mod
      block_32 = lambda do ||
        v_33 = sub_2.call(c_3, mod_31)
        case v_33
        when false
          v_34 = true
          v_34
        when true
          v_35 = sub_2.call(c_3, host_30)
          v_35
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      end
      v_36 = reach_1.call(c_3, host_30)
      case v_36
      when false
        block_32.call()
      when true
        v_37 = reach_1.call(c_3, mod_31)
        case v_37
        when false
          v_37
        when true
          block_32.call()
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprSingletonDef
      target_38 = x_4.field_target
      name_39 = x_4.field_name
      body_40 = x_4.field_body
      v_41 = self.expr_mixins_closed(reach_1, sub_2, c_3, body_40)
      v_41
    when ExprSingletonCall
      target_42 = x_4.field_target
      name_43 = x_4.field_name
      args_44 = x_4.field_args
      v_45 = self.expr_list_mixins_closed(reach_1, sub_2, c_3, args_44)
      v_45
    when ExprConstAlias
      name_46 = x_4.field_name
      target_47 = x_4.field_target
      block_48 = lambda do |v_49|
        v_50 = v_49
        case v_50
        when false
          v_50
        when true
          v_51 = sub_2.call(c_3, name_46)
          v_52 = sub_2.call(c_3, target_47)
          case v_52
          when false
            case v_51
            when false
              v_50
            when true
              v_52
            else
              ::Kernel.raise ::ArgumentError, "invalid constructor"
            end
          when true
            v_51
          else
            ::Kernel.raise ::ArgumentError, "invalid constructor"
          end
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      end
      v_53 = reach_1.call(c_3, name_46)
      v_54 = reach_1.call(c_3, target_47)
      case v_54
      when false
        case v_53
        when false
          v_55 = true
          v_56 = v_55
          block_48.call(v_56)
        when true
          v_57 = v_54
          block_48.call(v_57)
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      when true
        v_58 = v_53
        block_48.call(v_58)
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprExt
      hyps_59 = x_4.field_hyps
      recv_60 = x_4.field_recv
      args_61 = x_4.field_args
      blk_62 = x_4.field_blk
      v_63 = self.expr_opt_mixins_closed(reach_1, sub_2, c_3, recv_60)
      case v_63
      when false
        v_63
      when true
        v_64 = self.expr_list_mixins_closed(reach_1, sub_2, c_3, args_61)
        case v_64
        when false
          v_64
        when true
          v_65 = self.expr_opt_mixins_closed(reach_1, sub_2, c_3, blk_62)
          v_65
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprGiven
      site_66 = x_4.field_site
      ty_67 = x_4.field_ty
      inner_68 = x_4.field_inner
      v_69 = self.expr_mixins_closed(reach_1, sub_2, c_3, inner_68)
      v_69
    when ExprHavocAt
      host_70 = x_4.field_host
      reason_71 = x_4.field_reason
      v_72 = reach_1.call(c_3, host_70)
      case v_72
      when false
        v_73 = true
        v_73
      when true
        v_74 = false
        v_74
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      v_75 = true
      v_75
    end
  end

  def self.expr_opt_mixins_closed(reach_1, sub_2, c_3, x_4)
    case x_4
    when None
      v_5 = true
      v_5
    when Some
      val_6 = x_4.value
      v_7 = self.expr_mixins_closed(reach_1, sub_2, c_3, val_6)
      v_7
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_list_mixins_closed(reach_1, sub_2, c_3, x_4)
    case x_4
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_5 = true
      v_5
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_6 = x_4.first
      tail_7 = x_4.drop(1)
      v_8 = self.expr_mixins_closed(reach_1, sub_2, c_3, head_6)
      case v_8
      when false
        v_8
      when true
        v_9 = self.expr_list_mixins_closed(reach_1, sub_2, c_3, tail_7)
        v_9
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_program_reach_closed_spec_2(reach_1, sub_2, c_3, x_4)
    case x_4
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_5 = true
      v_5
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_6 = x_4.first
      tail_7 = x_4.drop(1)
      v_8 = self.expr_mixins_closed(reach_1, sub_2, c_3, head_6)
      case v_8
      when false
        v_8
      when true
        v_9 = self.list_all_at_program_reach_closed_spec_2(reach_1, sub_2, c_3, tail_7)
        v_9
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_ty_with_given(expr_ty_1, x_2)
    case x_2
    when ExprGiven
      site_3 = x_2.field_site
      ty_4 = x_2.field_ty
      inner_5 = x_2.field_inner
      v_6 = TyUntyped.new()
      v_7 = self.inst_decidable_eq_ty(ty_4, v_6)
      v_8 = v_7
      case v_8
      when false
        v_9 = Some.new(ty_4)
        v_9
      when true
        v_10 = None.new
        v_10
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      v_11 = expr_ty_1.call(x_2)
      v_11
    end
  end

  def self.program_writes_reachable(reach_1, c_2, x_3, p_4)
    v_5 = p_4.field_classes
    v_6 = ::Array.new
    v_7 = self.list_filter_tr_loop_at_program_writes_reachable_spec_1(reach_1, c_2, v_5, v_6)
    v_8 = 0
    v_9 = ::Array.new
    v_10 = self.list_flat_map_tr_go_at_program_writes_reachable_spec_2(x_3, v_7, v_9)
    v_11 = p_4.field_top_level
    v_12 = self.list_flat_map_tr_go_at_program_writes_reachable_spec_3(x_3, v_11, v_9)
    v_13 = v_10 + v_12
    v_13
  end

  def self.list_filter_tr_loop_at_program_writes_reachable_spec_1(reach_1, c_2, a_3, a_4)
    case a_3
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_5 = a_4.reverse
      v_5
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_6 = a_3.first
      tail_7 = a_3.drop(1)
      v_8 = head_6.field_name
      v_9 = reach_1.call(c_2, v_8)
      case v_9
      when false
        v_10 = self.list_filter_tr_loop_at_program_writes_reachable_spec_1(reach_1, c_2, tail_7, a_4)
        v_10
      when true
        v_11 = [head_6] + a_4
        v_12 = self.list_filter_tr_loop_at_program_writes_reachable_spec_1(reach_1, c_2, tail_7, v_11)
        v_12
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_flat_map_tr_go_at_program_writes_reachable_spec_2(x_1, a_2, a_3)
    case a_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = a_3
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = a_2.first
      tail_6 = a_2.drop(1)
      v_7 = head_5.field_methods
      v_8 = 0
      v_9 = ::Array.new
      v_10 = self.list_flat_map_tr_go_at_program_writes_reachable_spec_0(x_1, v_7, v_9)
      v_11 = self.list_foldl_at_array_append_list_spec_0(nil, a_3, v_10)
      v_12 = self.list_flat_map_tr_go_at_program_writes_reachable_spec_2(x_1, tail_6, v_11)
      v_12
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_flat_map_tr_go_at_program_writes_reachable_spec_0(x_1, a_2, a_3)
    case a_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = a_3
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = a_2.first
      tail_6 = a_2.drop(1)
      v_7 = head_5.field_body
      v_8 = self.expr_writes_to(x_1, v_7)
      v_9 = self.list_foldl_at_array_append_list_spec_0(nil, a_3, v_8)
      v_10 = self.list_flat_map_tr_go_at_program_writes_reachable_spec_0(x_1, tail_6, v_9)
      v_10
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_writes_to(x_1, x_2)
    block_3 = lambda do |e1_4, e2_5|
      v_6 = self.expr_writes_to(x_1, e1_4)
      v_7 = self.expr_writes_to(x_1, e2_5)
      v_8 = v_6 + v_7
      v_8
    end
    case x_2
    when ExprIvarWrite
      name_9 = x_2.field_name
      rhs_10 = x_2.field_rhs
      rest_11 = self.expr_writes_to(x_1, rhs_10)
      v_12 = string_eq(name_9, x_1)
      v_13 = v_12
      case v_13
      when false
        rest_11
      when true
        v_14 = [rhs_10] + rest_11
        v_14
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprSeq
      first_15 = x_2.field_first
      second_16 = x_2.field_second
      block_3.call(first_15, second_16)
    when ExprBranch
      cond_17 = x_2.field_cond
      then_branch_18 = x_2.field_then_branch
      else_branch_19 = x_2.field_else_branch
      v_20 = self.expr_writes_to(x_1, cond_17)
      v_21 = self.expr_writes_to(x_1, then_branch_18)
      v_22 = v_20 + v_21
      v_23 = self.expr_writes_to(x_1, else_branch_19)
      v_24 = v_22 + v_23
      v_24
    when ExprLoop
      cond_25 = x_2.field_cond
      body_26 = x_2.field_body
      block_3.call(cond_25, body_26)
    when ExprCall
      recv_27 = x_2.field_recv
      name_28 = x_2.field_name
      args_29 = x_2.field_args
      blk_30 = x_2.field_blk
      v_31 = self.expr_opt_writes_to(x_1, recv_27)
      v_32 = self.expr_list_writes_to(x_1, args_29)
      v_33 = v_31 + v_32
      v_34 = self.expr_opt_writes_to(x_1, blk_30)
      v_35 = v_33 + v_34
      v_35
    when ExprSingletonCall
      target_36 = x_2.field_target
      name_37 = x_2.field_name
      args_38 = x_2.field_args
      v_39 = self.expr_list_writes_to(x_1, args_38)
      v_39
    when ExprExt
      hyps_40 = x_2.field_hyps
      recv_41 = x_2.field_recv
      args_42 = x_2.field_args
      blk_43 = x_2.field_blk
      v_44 = self.expr_opt_writes_to(x_1, recv_41)
      v_45 = self.expr_list_writes_to(x_1, args_42)
      v_46 = v_44 + v_45
      v_47 = self.expr_opt_writes_to(x_1, blk_43)
      v_48 = v_46 + v_47
      v_48
    when ExprGiven
      site_49 = x_2.field_site
      ty_50 = x_2.field_ty
      inner_51 = x_2.field_inner
      v_52 = self.expr_writes_to(x_1, inner_51)
      v_52
    else
      v_53 = ::Array.new
      v_53
    end
  end

  def self.expr_opt_writes_to(x_1, x_2)
    case x_2
    when None
      v_3 = ::Array.new
      v_3
    when Some
      val_4 = x_2.value
      v_5 = self.expr_writes_to(x_1, val_4)
      v_5
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_list_writes_to(x_1, x_2)
    case x_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      x_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_3 = x_2.first
      tail_4 = x_2.drop(1)
      v_5 = self.expr_writes_to(x_1, head_3)
      v_6 = self.expr_list_writes_to(x_1, tail_4)
      v_7 = v_5 + v_6
      v_7
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_flat_map_tr_go_at_program_writes_reachable_spec_3(x_1, a_2, a_3)
    case a_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = a_3
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = a_2.first
      tail_6 = a_2.drop(1)
      v_7 = self.expr_writes_to(x_1, head_5)
      v_8 = self.list_foldl_at_array_append_list_spec_0(nil, a_3, v_7)
      v_9 = self.list_flat_map_tr_go_at_program_writes_reachable_spec_3(x_1, tail_6, v_8)
      v_9
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.map_option(v_1, v_2, f_3, x_4)
    case x_4
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_5 = ::Array.new
      v_6 = Some.new(v_5)
      v_6
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_7 = x_4.first
      tail_8 = x_4.drop(1)
      v_9 = f_3.call(head_7)
      case v_9
      when Some
        val_10 = v_9.value
        v_11 = self.map_option(nil, nil, f_3, tail_8)
        case v_11
        when Some
          val_12 = v_11.value
          v_13 = [val_10] + val_12
          v_14 = Some.new(v_13)
          v_14
        else
          v_15 = None.new
          v_15
        end
      else
        v_16 = None.new
        v_16
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_of_union(x_1)
    case x_1
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_2 = ChainRbsUntyped.new()
      v_2
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_3 = x_1.first
      tail_4 = x_1.drop(1)
      case tail_4
      when ->(xs) { xs.is_a?(::Array) && xs.empty? }
        v_5 = self.chain_of_ty(head_3)
        v_5
      else
        v_6 = self.chain_of_ty(head_3)
        v_7 = self.chain_of_union(tail_4)
        v_8 = ChainRbsUnion.new(v_6, v_7)
        v_8
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_derive_ivar(v_1, expr_ty_2, reach_3, sub_4, p_5, c_6, x_7)
    v_8 = self.infer_ivar_type(v_1, expr_ty_2, reach_3, sub_4, p_5, c_6, x_7)
    case v_8
    when None
      v_9 = None.new
      v_9
    when Some
      val_10 = v_8.value
      v_11 = self.chain_of_union(val_10)
      v_12 = Some.new(v_11)
      v_12
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.chain_derive_result(v_1, expr_ty_2, reach_3, sub_4, p_5, c_6, m_7)
    v_8 = self.infer_result_type(v_1, expr_ty_2, reach_3, sub_4, p_5, c_6, m_7)
    case v_8
    when None
      v_9 = None.new
      v_9
    when Some
      val_10 = v_8.value
      v_11 = self.chain_of_union(val_10)
      v_12 = Some.new(v_11)
      v_12
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.infer_result_type(v_1, expr_ty_2, reach_3, sub_4, p_5, c_6, m_7)
    v_8 = p_5.field_classes
    v_9 = v_8.size
    v_10 = 1
    v_11 = v_9 + v_10
    v_12 = self.infer_result_type_fuel(v_11, v_1, expr_ty_2, reach_3, sub_4, p_5, c_6, m_7)
    v_12
  end

  def self.infer_result_type_fuel(fuel_1, v_2, expr_ty_3, reach_4, sub_5, p_6, c_7, m_8)
    v_9 = self.program_has_havoc(p_6)
    case v_9
    when false
      v_10 = self.program_hyps_in(v_2, p_6)
      case v_10
      when false
        v_11 = None.new
        v_11
      when true
        v_12 = self.program_aliases_outside(reach_4, c_7, p_6)
        case v_12
        when false
          v_13 = None.new
          v_13
        when true
          v_14 = "Class"
          v_15 = string_eq(c_7, v_14)
          v_16 = v_15
          case v_16
          when false
            v_17 = self.program_reach_closed(reach_4, sub_5, c_7, p_6)
            case v_17
            when false
              v_18 = None.new
              v_18
            when true
              v_19 = self.program_unique_method_body(reach_4, c_7, m_8, p_6)
              case v_19
              when None
                v_20 = None.new
                v_20
              when Some
                val_21 = v_19.value
                v_22 = self.infer_expr_result_ty(fuel_1, v_2, expr_ty_3, reach_4, sub_5, p_6, c_7, val_21)
                v_22
              else
                ::Kernel.raise ::ArgumentError, "invalid constructor"
              end
            else
              ::Kernel.raise ::ArgumentError, "invalid constructor"
            end
          when true
            v_23 = None.new
            v_23
          else
            ::Kernel.raise ::ArgumentError, "invalid constructor"
          end
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when true
      v_24 = None.new
      v_24
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.program_aliases_outside(reach_1, c_2, p_3)
    v_4 = p_3.field_classes
    v_5 = self.list_all_at_program_aliases_outside_spec_1(reach_1, c_2, v_4)
    case v_5
    when false
      v_5
    when true
      v_6 = p_3.field_top_level
      v_7 = self.list_all_at_program_aliases_outside_spec_2(reach_1, c_2, v_6)
      v_7
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_program_aliases_outside_spec_1(reach_1, c_2, x_3)
    case x_3
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = true
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = x_3.first
      tail_6 = x_3.drop(1)
      v_7 = head_5.field_methods
      v_8 = self.list_all_at_program_aliases_outside_spec_0(reach_1, c_2, v_7)
      case v_8
      when false
        v_8
      when true
        v_9 = self.list_all_at_program_aliases_outside_spec_1(reach_1, c_2, tail_6)
        v_9
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_program_aliases_outside_spec_0(reach_1, c_2, x_3)
    case x_3
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = true
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = x_3.first
      tail_6 = x_3.drop(1)
      v_7 = head_5.field_body
      v_8 = self.expr_aliases_outside(reach_1, c_2, v_7)
      case v_8
      when false
        v_8
      when true
        v_9 = self.list_all_at_program_aliases_outside_spec_0(reach_1, c_2, tail_6)
        v_9
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_aliases_outside(reach_1, c_2, x_3)
    block_4 = lambda do |e1_5, e2_6|
      v_7 = self.expr_aliases_outside(reach_1, c_2, e1_5)
      case v_7
      when false
        v_7
      when true
        v_8 = self.expr_aliases_outside(reach_1, c_2, e2_6)
        v_8
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    end
    case x_3
    when ExprIvarWrite
      name_9 = x_3.field_name
      rhs_10 = x_3.field_rhs
      v_11 = self.expr_aliases_outside(reach_1, c_2, rhs_10)
      v_11
    when ExprSeq
      first_12 = x_3.field_first
      second_13 = x_3.field_second
      block_4.call(first_12, second_13)
    when ExprBranch
      cond_14 = x_3.field_cond
      then_branch_15 = x_3.field_then_branch
      else_branch_16 = x_3.field_else_branch
      v_17 = self.expr_aliases_outside(reach_1, c_2, cond_14)
      case v_17
      when false
        v_17
      when true
        v_18 = self.expr_aliases_outside(reach_1, c_2, then_branch_15)
        case v_18
        when false
          v_18
        when true
          v_19 = self.expr_aliases_outside(reach_1, c_2, else_branch_16)
          v_19
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprLoop
      cond_20 = x_3.field_cond
      body_21 = x_3.field_body
      block_4.call(cond_20, body_21)
    when ExprCall
      recv_22 = x_3.field_recv
      name_23 = x_3.field_name
      args_24 = x_3.field_args
      blk_25 = x_3.field_blk
      v_26 = self.expr_opt_aliases_outside(reach_1, c_2, recv_22)
      case v_26
      when false
        v_26
      when true
        v_27 = self.expr_list_aliases_outside(reach_1, c_2, args_24)
        case v_27
        when false
          v_27
        when true
          v_28 = self.expr_opt_aliases_outside(reach_1, c_2, blk_25)
          v_28
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprSingletonDef
      target_29 = x_3.field_target
      name_30 = x_3.field_name
      body_31 = x_3.field_body
      v_32 = self.expr_aliases_outside(reach_1, c_2, body_31)
      v_32
    when ExprSingletonCall
      target_33 = x_3.field_target
      name_34 = x_3.field_name
      args_35 = x_3.field_args
      v_36 = self.expr_list_aliases_outside(reach_1, c_2, args_35)
      v_36
    when ExprAliasMethod
      target_37 = x_3.field_target
      new_name_38 = x_3.field_new_name
      old_name_39 = x_3.field_old_name
      v_40 = reach_1.call(c_2, target_37)
      case v_40
      when false
        v_41 = true
        v_41
      when true
        v_42 = false
        v_42
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprExt
      hyps_43 = x_3.field_hyps
      recv_44 = x_3.field_recv
      args_45 = x_3.field_args
      blk_46 = x_3.field_blk
      v_47 = self.expr_opt_aliases_outside(reach_1, c_2, recv_44)
      case v_47
      when false
        v_47
      when true
        v_48 = self.expr_list_aliases_outside(reach_1, c_2, args_45)
        case v_48
        when false
          v_48
        when true
          v_49 = self.expr_opt_aliases_outside(reach_1, c_2, blk_46)
          v_49
        else
          ::Kernel.raise ::ArgumentError, "invalid constructor"
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprGiven
      site_50 = x_3.field_site
      ty_51 = x_3.field_ty
      inner_52 = x_3.field_inner
      v_53 = self.expr_aliases_outside(reach_1, c_2, inner_52)
      v_53
    else
      v_54 = true
      v_54
    end
  end

  def self.expr_opt_aliases_outside(reach_1, c_2, x_3)
    case x_3
    when None
      v_4 = true
      v_4
    when Some
      val_5 = x_3.value
      v_6 = self.expr_aliases_outside(reach_1, c_2, val_5)
      v_6
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.expr_list_aliases_outside(reach_1, c_2, x_3)
    case x_3
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = true
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = x_3.first
      tail_6 = x_3.drop(1)
      v_7 = self.expr_aliases_outside(reach_1, c_2, head_5)
      case v_7
      when false
        v_7
      when true
        v_8 = self.expr_list_aliases_outside(reach_1, c_2, tail_6)
        v_8
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_all_at_program_aliases_outside_spec_2(reach_1, c_2, x_3)
    case x_3
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = true
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = x_3.first
      tail_6 = x_3.drop(1)
      v_7 = self.expr_aliases_outside(reach_1, c_2, head_5)
      case v_7
      when false
        v_7
      when true
        v_8 = self.list_all_at_program_aliases_outside_spec_2(reach_1, c_2, tail_6)
        v_8
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.program_unique_method_body(reach_1, c_2, m_3, p_4)
    v_5 = self.program_reachable_defs(reach_1, c_2, m_3, p_4)
    case v_5
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_6 = v_5.first
      tail_7 = v_5.drop(1)
      case head_6
      when ::Array
        fst_8 = head_6.fetch(0)
        snd_9 = head_6.fetch(1)
        case tail_7
        when ->(xs) { xs.is_a?(::Array) && xs.empty? }
          v_10 = string_eq(fst_8, c_2)
          v_11 = v_10
          case v_11
          when false
            v_12 = None.new
            v_12
          when true
            v_13 = Some.new(snd_9)
            v_13
          else
            ::Kernel.raise ::ArgumentError, "invalid constructor"
          end
        else
          v_14 = None.new
          v_14
        end
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      v_15 = None.new
      v_15
    end
  end

  def self.program_reachable_defs(reach_1, c_2, m_3, p_4)
    v_5 = p_4.field_classes
    v_6 = ::Array.new
    v_7 = self.list_filter_tr_loop_at_program_writes_reachable_spec_1(reach_1, c_2, v_5, v_6)
    v_8 = 0
    v_9 = ::Array.new
    v_10 = self.list_flat_map_tr_go_at_program_reachable_defs_spec_2(m_3, v_7, v_9)
    v_10
  end

  def self.list_flat_map_tr_go_at_program_reachable_defs_spec_2(m_1, a_2, a_3)
    case a_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = a_3
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = a_2.first
      tail_6 = a_2.drop(1)
      v_7 = head_5.field_methods
      v_8 = ::Array.new
      v_9 = self.list_filter_tr_loop_at_program_reachable_defs_spec_0(m_1, v_7, v_8)
      v_10 = ::Array.new
      v_11 = self.list_map_tr_loop_at_program_reachable_defs_spec_1(head_5, v_9, v_10)
      v_12 = self.list_foldl_at_array_append_list_spec_0(nil, a_3, v_11)
      v_13 = self.list_flat_map_tr_go_at_program_reachable_defs_spec_2(m_1, tail_6, v_12)
      v_13
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_filter_tr_loop_at_program_reachable_defs_spec_0(m_1, a_2, a_3)
    case a_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = a_3.reverse
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = a_2.first
      tail_6 = a_2.drop(1)
      v_7 = head_5.field_name
      v_8 = string_eq(v_7, m_1)
      v_9 = v_8
      case v_9
      when false
        v_10 = self.list_filter_tr_loop_at_program_reachable_defs_spec_0(m_1, tail_6, a_3)
        v_10
      when true
        v_11 = [head_5] + a_3
        v_12 = self.list_filter_tr_loop_at_program_reachable_defs_spec_0(m_1, tail_6, v_11)
        v_12
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.list_map_tr_loop_at_program_reachable_defs_spec_1(cls_1, a_2, a_3)
    case a_2
    when ->(xs) { xs.is_a?(::Array) && xs.empty? }
      v_4 = a_3.reverse
      v_4
    when ->(xs) { xs.is_a?(::Array) && !xs.empty? }
      head_5 = a_2.first
      tail_6 = a_2.drop(1)
      v_7 = cls_1.field_name
      v_8 = head_5.field_body
      v_9 = pair(v_7, v_8)
      v_10 = [v_9] + a_3
      v_11 = self.list_map_tr_loop_at_program_reachable_defs_spec_1(cls_1, tail_6, v_10)
      v_11
    else
      ::Kernel.raise ::ArgumentError, "invalid constructor"
    end
  end

  def self.infer_expr_result_ty(fuel_1, v_2, expr_ty_3, reach_4, sub_5, p_6, c_7, x_8)
    case x_8
    when ExprLit
      t_9 = x_8.field_t
      v_10 = expr_ty_3.call(x_8)
      case v_10
      when None
        v_11 = None.new
        v_11
      when Some
        val_12 = v_10.value
        v_13 = ::Array.new
        v_14 = [val_12] + v_13
        v_15 = Some.new(v_14)
        v_15
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprIvarWrite
      name_16 = x_8.field_name
      rhs_17 = x_8.field_rhs
      v_18 = expr_ty_3.call(x_8)
      case v_18
      when None
        v_19 = None.new
        v_19
      when Some
        val_20 = v_18.value
        v_21 = ::Array.new
        v_22 = [val_20] + v_21
        v_23 = Some.new(v_22)
        v_23
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprIvarRead
      name_24 = x_8.field_name
      v_25 = self.infer_ivar_type(v_2, expr_ty_3, reach_4, sub_5, p_6, c_7, name_24)
      v_25
    when ExprSeq
      first_26 = x_8.field_first
      second_27 = x_8.field_second
      v_28 = expr_ty_3.call(x_8)
      case v_28
      when None
        v_29 = self.infer_expr_result_ty(fuel_1, v_2, expr_ty_3, reach_4, sub_5, p_6, c_7, second_27)
        v_29
      when Some
        val_30 = v_28.value
        v_31 = ::Array.new
        v_32 = [val_30] + v_31
        v_33 = Some.new(v_32)
        v_33
      else
        ::Kernel.raise ::ArgumentError, "invalid constructor"
      end
    when ExprBranch
      cond_34 = x_8.field_cond
      then_branch_35 = x_8.field_then_branch
      else_branch_36 = x_8.field_else_branch
      v_37 = self.infer_expr_result_ty(fuel_1, v_2, expr_ty_3, reach_4, sub_5, p_6, c_7, then_branch_35)
      case v_37
      when Some
        val_38 = v_37.value
        v_39 = self.infer_expr_result_ty(fuel_1, v_2, expr_ty_3, reach_4, sub_5, p_6, c_7, else_branch_36)
        case v_39
        when Some
          val_40 = v_39.value
          v_41 = val_38 + val_40
          v_42 = Some.new(v_41)
          v_42
        else
          v_43 = None.new
          v_43
        end
      else
        v_44 = None.new
        v_44
      end
    when ExprCall
      recv_45 = x_8.field_recv
      name_46 = x_8.field_name
      args_47 = x_8.field_args
      blk_48 = x_8.field_blk
      case recv_45
      when None
        case args_47
        when ->(xs) { xs.is_a?(::Array) && xs.empty? }
          case blk_48
          when None
            case fuel_1
            when 0
              v_49 = None.new
              v_49
            when (1..)
              n_50 = fuel_1 - 1
              v_51 = self.infer_result_type_fuel(n_50, v_2, expr_ty_3, reach_4, sub_5, p_6, c_7, name_46)
              v_51
            else
              ::Kernel.raise ::ArgumentError, "invalid constructor"
            end
          else
            v_52 = None.new
            v_52
          end
        else
          v_53 = None.new
          v_53
        end
      else
        v_54 = None.new
        v_54
      end
    else
      v_55 = None.new
      v_55
    end
  end
end
