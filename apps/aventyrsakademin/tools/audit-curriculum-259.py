"""Reproducible coverage inventory; block labels are evidence of planned content, not full curriculum certification."""
import collections as C
import json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def main():
    report={}
    for file in ('question-bank-teacher-review-v1.json','adult-question-bank-v1.json'):
        bank=json.loads((ROOT/file).read_text())
        for sid,subject in bank['subjects'].items():
            for block in subject['blocks']:
                key=f"{block['grade']}:{sid}"
                rec=report.setdefault(key,{'levels':0,'records':0,'block_labels':{},'source_difficulty':{}})
                rec['levels']+=1
                title=block['title']
                rec['block_labels'][title]=rec['block_labels'].get(title,0)+1
                for q in block['practiceQuestions']+block.get('practiceAlternatives',[])+block['diagnostic']['questions']:
                    rec['records']+=1
                    d=str(q.get('difficulty','unlabelled'))
                    rec['source_difficulty'][d]=rec['source_difficulty'].get(d,0)+1
    assert len(report)==42
    assert sum(x['records'] for x in report.values())==5534
    assert sum(x['levels'] for x in report.values())==459
    output=json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+'\n'
    path=ROOT/'tools/quality-curriculum-inventory-259.json'
    if '--check' in __import__('sys').argv: assert path.read_text()==output
    else: path.write_text(output)
if __name__=='__main__':main()
