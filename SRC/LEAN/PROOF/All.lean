import PROOF.FileIntegrity
import PROOF.SaveSafety
import PROOF.Privacy
import PROOF.Resources
import PROOF.Encoding
import PROOF.Editing
import PROOF.Navigation

-- Every public specification must have a proof of exactly its stated proposition.
#check (LeanEditProofs.loaded_unchanged_bytes : LeanEditSpec.loaded_unchanged_bytes)
#print axioms LeanEditProofs.loaded_unchanged_bytes
#check (LeanEditProofs.unchanged_reload : LeanEditSpec.unchanged_reload)
#print axioms LeanEditProofs.unchanged_reload
#check (LeanEditProofs.unchanged_reload_io : LeanEditSpec.unchanged_reload_io)
#print axioms LeanEditProofs.unchanged_reload_io
#check (LeanEditProofs.decode_records_original : LeanEditSpec.decode_records_original)
#print axioms LeanEditProofs.decode_records_original
#check (LeanEditProofs.successful_decode_io : LeanEditSpec.successful_decode_io)
#print axioms LeanEditProofs.successful_decode_io
#check (LeanEditProofs.unchanged_bytes : LeanEditSpec.unchanged_bytes)
#print axioms LeanEditProofs.unchanged_bytes
#check (LeanEditProofs.unchanged_without_original : LeanEditSpec.unchanged_without_original)
#print axioms LeanEditProofs.unchanged_without_original
#check (LeanEditProofs.utf8_roundtrip : LeanEditSpec.utf8_roundtrip)
#print axioms LeanEditProofs.utf8_roundtrip
#check (LeanEditProofs.invalid_utf8_rejected : LeanEditSpec.invalid_utf8_rejected)
#print axioms LeanEditProofs.invalid_utf8_rejected
#check (LeanEditProofs.absent_document_is_empty : LeanEditSpec.absent_document_is_empty)
#print axioms LeanEditProofs.absent_document_is_empty
#check (LeanEditProofs.saveDocument_decomposition : LeanEditSpec.saveDocument_decomposition)
#print axioms LeanEditProofs.saveDocument_decomposition
#check (LeanEditProofs.rejected_save_is_error : LeanEditSpec.rejected_save_is_error)
#print axioms LeanEditProofs.rejected_save_is_error
#check (LeanEditProofs.conflict_iff : LeanEditSpec.conflict_iff)
#print axioms LeanEditProofs.conflict_iff
#check (LeanEditProofs.same_path_conflict_iff : LeanEditSpec.same_path_conflict_iff)
#print axioms LeanEditProofs.same_path_conflict_iff
#check (LeanEditProofs.save_as_existing_conflicts : LeanEditSpec.save_as_existing_conflicts)
#print axioms LeanEditProofs.save_as_existing_conflicts
#check (LeanEditProofs.deleted_file_conflicts : LeanEditSpec.deleted_file_conflicts)
#print axioms LeanEditProofs.deleted_file_conflicts
#check (LeanEditProofs.new_file_allowed : LeanEditSpec.new_file_allowed)
#print axioms LeanEditProofs.new_file_allowed
#check (LeanEditProofs.explicit_overwrite_allowed : LeanEditSpec.explicit_overwrite_allowed)
#print axioms LeanEditProofs.explicit_overwrite_allowed
#check (LeanEditProofs.local_shell_rejected : LeanEditSpec.local_shell_rejected)
#print axioms LeanEditProofs.local_shell_rejected
#check (LeanEditProofs.local_print_rejected : LeanEditSpec.local_print_rejected)
#print axioms LeanEditProofs.local_print_rejected
#check (LeanEditProofs.remote_file_rejected : LeanEditSpec.remote_file_rejected)
#print axioms LeanEditProofs.remote_file_rejected
#check (LeanEditProofs.admitted_file_is_local : LeanEditSpec.admitted_file_is_local)
#print axioms LeanEditProofs.admitted_file_is_local
#check (LeanEditProofs.local_export_rejected : LeanEditSpec.local_export_rejected)
#print axioms LeanEditProofs.local_export_rejected
#check (LeanEditProofs.unrestricted_export : LeanEditSpec.unrestricted_export)
#print axioms LeanEditProofs.unrestricted_export
#check (LeanEditProofs.budget_rejects_without_effects : LeanEditSpec.budget_rejects_without_effects)
#print axioms LeanEditProofs.budget_rejects_without_effects
#check (LeanEditProofs.oversized_file_rejected : LeanEditSpec.oversized_file_rejected)
#print axioms LeanEditProofs.oversized_file_rejected
#check (LeanEditProofs.special_file_rejected : LeanEditSpec.special_file_rejected)
#print axioms LeanEditProofs.special_file_rejected
#check (LeanEditProofs.native_file_policy_connection : LeanEditSpec.native_file_policy_connection)
#print axioms LeanEditProofs.native_file_policy_connection
#check (LeanEditProofs.admitted_file_size : LeanEditSpec.admitted_file_size)
#print axioms LeanEditProofs.admitted_file_size
#check (LeanEditProofs.admitted_file_regular : LeanEditSpec.admitted_file_regular)
#print axioms LeanEditProofs.admitted_file_regular
#check (LeanEditProofs.bounded_append_rejects : LeanEditSpec.bounded_append_rejects)
#print axioms LeanEditProofs.bounded_append_rejects
#check (LeanEditProofs.bounded_append_content : LeanEditSpec.bounded_append_content)
#print axioms LeanEditProofs.bounded_append_content
#check (LeanEditProofs.bounded_append_size : LeanEditSpec.bounded_append_size)
#print axioms LeanEditProofs.bounded_append_size
#check (LeanEditProofs.admitted_iff : LeanEditSpec.admitted_iff)
#print axioms LeanEditProofs.admitted_iff
#check (LeanEditProofs.admitted_sum_bounds : LeanEditSpec.admitted_sum_bounds)
#print axioms LeanEditProofs.admitted_sum_bounds
#check (LeanEditProofs.budget_accepts : LeanEditSpec.budget_accepts)
#print axioms LeanEditProofs.budget_accepts
#check (LeanEditProofs.changed_bom_encoding : LeanEditSpec.changed_bom_encoding)
#print axioms LeanEditProofs.changed_bom_encoding
#check (LeanEditProofs.changed_no_bom_encoding : LeanEditSpec.changed_no_bom_encoding)
#print axioms LeanEditProofs.changed_no_bom_encoding
#check (LeanEditProofs.changed_bom_prefix : LeanEditSpec.changed_bom_prefix)
#print axioms LeanEditProofs.changed_bom_prefix
#check (LeanEditProofs.changed_bom_size : LeanEditSpec.changed_bom_size)
#print axioms LeanEditProofs.changed_bom_size
#check (LeanEditProofs.indent_roundtrip : LeanEditSpec.indent_roundtrip)
#print axioms LeanEditProofs.indent_roundtrip
#check (LeanEditProofs.indent_zero : LeanEditSpec.indent_zero)
#print axioms LeanEditProofs.indent_zero
#check (LeanEditProofs.indent_line_roundtrip : LeanEditSpec.indent_line_roundtrip)
#print axioms LeanEditProofs.indent_line_roundtrip
#check (LeanEditProofs.indent_line_zero : LeanEditSpec.indent_line_zero)
#print axioms LeanEditProofs.indent_line_zero
#check (LeanEditProofs.word_navigation_bounded : LeanEditSpec.word_navigation_bounded)
#print axioms LeanEditProofs.word_navigation_bounded
#check (LeanEditProofs.word_forward_bounds : LeanEditSpec.word_forward_bounds)
#print axioms LeanEditProofs.word_forward_bounds
#check (LeanEditProofs.word_backward_bounds : LeanEditSpec.word_backward_bounds)
#print axioms LeanEditProofs.word_backward_bounds
#check (LeanEditProofs.slice_length : LeanEditSpec.slice_length)
#print axioms LeanEditProofs.slice_length
#check (LeanEditProofs.slice_bounded : LeanEditSpec.slice_bounded)
#print axioms LeanEditProofs.slice_bounded
#check (LeanEditProofs.slice_no_growth : LeanEditSpec.slice_no_growth)
#print axioms LeanEditProofs.slice_no_growth
#check (LeanEditProofs.slice_reversed_empty : LeanEditSpec.slice_reversed_empty)
#print axioms LeanEditProofs.slice_reversed_empty
