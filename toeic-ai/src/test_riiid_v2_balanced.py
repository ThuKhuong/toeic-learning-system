import unittest
import numpy as np
import pandas as pd
from audit_riiid_v2_balanced import coverage_only


class BalancedSelectionTests(unittest.TestCase):
    def metadata(self):
        frame=pd.DataFrame([dict(row_id=i,user_id=1,timestamp=i,content_id=i,content_type_id=0,task_container_id=i) for i in range(70)])
        parts=np.array([i%7+1 for i in range(70)],dtype=np.int8)
        return frame,parts

    def test_metadata_suffices_without_any_correctness_labels(self):
        frame,parts=self.metadata()
        self.assertTrue(coverage_only(frame,parts,minimum=2))
        self.assertFalse(coverage_only(frame,parts,minimum=3))

    def test_selection_refuses_label_column(self):
        frame,parts=self.metadata();frame['answered_correctly']=1
        with self.assertRaises(ValueError):coverage_only(frame,parts,minimum=2)

    def test_repeated_tail_items_cannot_supply_independent_coverage(self):
        frame,parts=self.metadata();frame['content_id']=frame.content_id%14
        self.assertFalse(coverage_only(frame,parts,minimum=2))

    def test_one_missing_part_prevents_seven_part_eligibility(self):
        frame,parts=self.metadata();parts[parts==7]=6
        self.assertFalse(coverage_only(frame,parts,minimum=2))


if __name__=='__main__':
    unittest.main()
