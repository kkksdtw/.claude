---
name: deslop
description: 커밋 전에 이 브랜치가 새로 넣은 코드에서 AI가 만든 군더더기(불필요한 주석, 과한 방어 코드, any 캐스팅, 깊은 중첩)를 동작을 바꾸지 않고 지운다. pstack의 커밋 전 단계에서, 또는 코드의 군더더기를 지워 달라는 요청에 사용한다. 트리거 — "/deslop", "deslop 해줘".
---

# 코드 군더더기 지우기

PR의 base(없으면 `main`)와 비교한 diff를 읽고, 이 브랜치가 새로 넣은 군더더기를 지운다. 아직 커밋하지 않은 변경과 새 파일도 포함한다.

## 지울 것

- 필요 없거나 주변 코드의 방식과 다른 주석
- 믿을 수 있는 경로에 어울리지 않는 방어 코드와 try/catch
- 타입 오류를 피하려고만 쓴 `any` 캐스팅
- early return으로 펼칠 수 있는 깊은 중첩
- 그 밖에 같은 파일과 주변 코드의 방식에서 벗어난 부분

## 지킬 것

- 분명한 버그를 고칠 때가 아니면 동작을 바꾸지 않는다.
- 이 브랜치 전에 있던 코드와 주석은 그대로 둔다.
- 넓게 다시 쓰지 않고 필요한 줄만 고친다.
- 고쳤으면 관련 테스트와 타입 검사를 다시 돌린다.
- 마지막 요약은 1~3문장으로 쓴다.

원문: [cursor/plugins의 deslop](https://github.com/cursor/plugins/blob/main/cursor-team-kit/skills/deslop/SKILL.md) (MIT, [LICENSE](LICENSE))
