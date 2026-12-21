---
description: Finalize development. Verification loop → code review → commit → ship (main: commit only / worktree: push + PR).
---

# Finalize and Ship

검증하고, 코드 리뷰를 거쳐, 커밋하고 ship한다. main 모드는 commit까지, worktree 모드는 push와 PR 생성까지다.

## 0. State Guard

[State Guard](../SKILL.md#state-guard)를 수행한다 (`currentPhase = "done"`).

## 1. Verification

`implVerifiedClean === true`이고 `verification`의 lint·build·test가 모두 `"pass"`면 impl에서 방금 통과했고 그 뒤 편집이 없다는 뜻이므로 건너뛰고 §2로 간다. 다음 경우에는 건너뛰지 않는다.

- `speed`가 `fast`다. impl에서 검증하지 않았으므로 여기가 유일한 검증 지점이다. fast인데 `implVerifiedClean`이 true면 state가 잘못 기록된 것이니 그 값을 믿지 않는다.
- `--only done`으로 재개했고 impl 이후 수동 편집이 있었을 수 있다. 애매하면 검증한다.

[Verification Loop](../SKILL.md#verification-loop)를 `attempts.doneVerify`로 수행한다.

## 2. Code Review

### 2a. 변경 파일 목록

아래 두 명령의 출력을 합쳐 만든다. untracked 신규 파일과 이미 커밋된 변경을 모두 포함하고, `plans/` 아래 파일은 뺀다.

```bash
git status --porcelain
git diff --name-only {baseBranch}...HEAD
```

### 2b. 리뷰어 실행

네 리뷰어를 한 메시지에서 동시에 Task로 띄우고 턴을 끝낸다 ([Waiting for Agents](../SKILL.md#waiting-for-agents)). 모델: [Models](../SKILL.md#models).

| 리뷰어 | subagent_type | 찾는 것 |
|--------|---------------|---------|
| security | `security-reviewer` | 보안 취약점 |
| code | `code-reviewer` | 스펙 충족, 정확성 버그, 패턴 일관성 |
| ponytail 렌즈 | `general-purpose` | 지울 수 있는 것. 앞의 둘은 빠진 것을 찾으므로, 이 자리가 없으면 리뷰 결과가 항상 순증가한다 |
| 컨벤션 렌즈 | `general-purpose` | 기존 방법이 있는데 새로 만든 것, 컨벤션 파일 위반, 기존 이름 형식과 다른 이름. 사람이 검수에서 가장 자주 되돌리는 종류인데 앞의 셋은 이것을 결함으로 보지 않는다 |

변경 파일이 25개를 넘으면 `code-reviewer`만 그룹으로 나눈다 (실측: 69파일 단일 리뷰가 8분 22초, 도구 호출 106회).

- 그룹은 §4a의 커밋 그룹 기준을 그대로 쓴다. 그룹이 1~2개로 수렴하면 나누지 않는다.
- 최대 3명. 더 쪼개면 그룹 사이의 맥락이 끊겨 놓치는 것이 생긴다.
- `security-reviewer`와 두 렌즈는 나누지 않는다. 취약점, 중복, 관례 일탈은 파일을 가로질러 성립한다.

**security · code 프롬프트:**

```
{workPath}의 변경분을 리뷰하세요.

- 기술 스택: {techStack}
- 플랜 파일: {planFile} (Requirements의 목표·비목표·수락 예시가 이번 변경의 의도입니다)
- 변경된 파일:
{변경 파일 목록. code-reviewer를 나눴으면 이 리뷰어의 그룹만}
- 변경분 확인: `git diff {baseBranch} -- {위 파일들}` (untracked 신규 파일은 전체가 변경분)

## 리뷰 관점
{security: 보안 취약점}
{code: ① 스펙 충족: 플랜의 수락 예시가 하나씩 구현되고 테스트됐는가, 요청되지 않은 동작이 추가되지 않았는가 ② 정확성 버그 ③ 기존 패턴과의 일관성}

플랜과 diff를 먼저 보고 필요한 파일만 전체를 읽으세요. 판단 대상은 변경된 줄과 그 줄이 영향을 주는 범위입니다. 변경 파일 밖은 일관성 확인에 꼭 필요할 때만 좁게 찾아보세요.

## 제약
- 파일을 만들거나 고치지 않습니다.
- CRITICAL/HIGH에는 evidence가 필요합니다: file:line과 함께, 어떤 입력·상태에서 어떤 잘못된 결과가 나오는지. 구체적인 실패 시나리오를 댈 수 없으면 MEDIUM 이하로 매기세요.

{code-reviewer만 삽입}
## 리뷰 동선
사람 리뷰어가 어디를 볼지 정리하세요. 이미 읽은 내용으로 판단하고 추가로 탐색하지 않습니다.
- 기준: "이 줄이 잘못됐을 때 사람만 알아챌 수 있는가?" 그렇다면 focus, 아니면 mechanical.
- focus: 설계 선택, 트랜잭션·동시성 경계, 에러 처리 분기, 기존 계약에 영향을 주는 지점. 중요도 순으로 최대 {나누지 않았으면 5 / 나눴으면 3}개, 줄 범위까지.
- mechanical: 테스트, 보일러플레이트, 자동 생성물, 추가 전용 마이그레이션. 패턴과 줄 수로 묶습니다.
- findings가 비어 있어도 focus는 채웁니다.

## 출력 형식
아래 JSON 하나만 출력하세요.
{
  "agent": "{security-reviewer | code-reviewer}",
  "findings": [
    { "severity": "CRITICAL | HIGH | MEDIUM | LOW", "finding": "...", "recommendation": "...", "file": "...", "evidence": "src/a.ts:42: ..." }
  ],
  "focus": [ { "file": "src/notification/send.ts", "lines": "42-88", "why": "재시도 백오프 로직" } ],
  "mechanical": [ { "files": "*.spec.ts", "lines": 312, "note": "E2E 테스트" } ]
}
focus와 mechanical은 code-reviewer만 채웁니다. 문제가 없으면 "findings": []
```

**ponytail 렌즈 프롬프트:**

```
{workPath}의 변경분에서 지울 수 있는 것만 찾으세요. 정확성 버그·보안·성능은 다른 리뷰어가 봅니다.

- 기술 스택: {techStack}
- 변경된 파일: {전체 변경 파일 목록}

위 파일을 읽고 아래 태그에 해당하는 것만 찾으세요.
- delete: 죽은 코드, 아무도 쓰지 않는 유연성, 요청되지 않은 기능. 대체물 없음
- stdlib: 표준 라이브러리에 있는 것을 손으로 구현. 함수명을 명시
- native: 플랫폼·프레임워크 기본 기능이 이미 하는 일. 기능명을 명시
- yagni: 구현체가 하나뿐인 추상화, 아무도 설정하지 않는 config, 호출부가 하나인 레이어
- shrink: 같은 로직을 더 짧게. 짧은 형태를 제시

지우자고 하지 않는 것: 입력 검증(신뢰 경계), 데이터 손실을 막는 에러 처리, 보안 조치, 접근성, 테스트. 플랜의 수락 예시를 확인하는 테스트는 군더더기가 아닙니다.

## 출력 형식
아래 JSON 하나만 출력하세요.
{
  "agent": "ponytail",
  "cuts": [
    { "file": "src/x.ts", "lines": "12-38", "tag": "stdlib", "what": "27줄 검증 클래스", "replacement": "...", "delta": -26 }
  ],
  "net": -120
}
지울 것이 없으면 "cuts": [], "net": 0
```

**컨벤션 렌즈 프롬프트:**

```
{workPath}의 변경분이 이 프로젝트의 기존 방식을 따랐는지만 확인하세요. 정확성 버그·보안·과잉설계는 다른 리뷰어가 봅니다.

- 기술 스택: {techStack}
- 컨벤션 파일: {conventionsFile} (이 프로젝트에서 정해진 방법입니다)
- 플랜 파일: {planFile} (New Surface 섹션이 이번에 새로 만들기로 승인된 것입니다)
- 변경된 파일: {전체 변경 파일 목록}
- 변경분 확인: `git diff {baseBranch} -- {위 파일들}` (untracked 신규 파일은 전체가 변경분)

변경분에서 새로 생긴 함수·클래스·파일·의존성·이름을 찾아 아래 태그에 해당하는 것만 보고하세요.
- reinvent: New Surface에 없는 신설인데, 같은 일을 하는 방법이 프레임워크나 기존 코드에 이미 있다. (예: 프레임워크의 설정 조회 API가 있는데 그것을 감싸는 검증 함수를 새로 만듦)
- rule: 컨벤션 파일의 행을 어겼다.
- naming: 새 파일명·식별자가 같은 디렉토리·같은 계층에 있는 기존 이름의 형식과 다르다.
- unplanned: New Surface에 없는 공용 함수·helper·추상화·의존성인데, 기존 방법은 찾지 못했다.

reinvent·rule·naming에는 existing이 필요합니다: 기존 방법이 실제로 쓰이는 file:line, 비교한 기존 이름의 file:line, 또는 컨벤션 파일의 행. 제시할 수 없으면 보고하지 않습니다. 기존 코드에 근거가 없는 취향 차이는 대상이 아닙니다.

## 제약
파일을 만들거나 고치지 않습니다.

## 출력 형식
아래 JSON 하나만 출력하세요.
{
  "agent": "convention",
  "deviations": [
    { "file": "src/x.ts", "lines": "5-20", "tag": "reinvent", "what": "assertConfig 함수", "existing": "src/coupon/coupon.module.ts:14: configService.getOrThrow 사용", "replacement": "configService.getOrThrow('KEY')" }
  ]
}
일탈이 없으면 "deviations": []
```

`conventionsFile`이 null이면 "컨벤션 파일" 줄과 rule 태그 줄을 뺀다. 이전 형식의 플랜이라 New Surface 섹션이 없으면 플랜 파일 줄의 괄호를 `(New Surface 섹션이 없으므로 작업 항목이 명시한 것만 승인된 것으로 봅니다)`로 바꾼다.

### 2c. 결과 처리

1. CRITICAL/HIGH를 [Findings Verification](../SKILL.md#findings-verification)으로 확인한다.
2. 확인된 CRITICAL/HIGH가 있으면 수정 루프를 돈다 (`attempts.codeFix`, normal 최대 2회 / fast 최대 1회): 카운터 +1, [Retry Log](../SKILL.md#retry-log) 기록, `implVerifiedClean = false` → 수정 → §1 검증을 다시 실행 → 그 지적을 낸 리뷰어를 다시 실행.
3. 한도에 도달했는데 CRITICAL/HIGH가 남으면 사용자 판단을 받는다 ([Escalation](../SKILL.md#escalation) 6번). fast의 한도가 1인 것은 수정 한 번으로 해소되지 않으면 사람이 봐야 하는 상황이라는 뜻이다.
4. MEDIUM 이하만 남으면 `auto`는 진행하고 (완료 보고에 합산), `gated`는 보고 후 진행 여부를 확인한다.

**ponytail `cuts`는 severity 규칙에 태우지 않는다.** 과잉설계 지적은 대부분 MEDIUM 이하라서 위 규칙에 넣으면 `auto`에서 통째로 버려진다. "고치는 diff가 지우는 diff보다 작은가"로 판단해 그 자리에서 처리한다.

| 분류 | 기준 | 처리 |
|------|------|------|
| 적용 | `delta`가 음수이고 수정이 기계적이며 그 파일 안에서 닫힌다 (stdlib·native 교체, 죽은 코드 삭제, 구현체 하나뿐인 추상화의 인라인화, shrink) | 적용한다 |
| 보류 | 여러 파일의 계약을 건드리거나 재설계가 필요하다 | 적용하지 않고 완료 보고에 한 줄 |
| 제외 | 입력 검증·보안·에러 처리·접근성·테스트에 걸린다 | 적용하지 않는다 |

**컨벤션 `deviations`도 severity 규칙에 태우지 않는다.** 같은 이유다: 관례 일탈은 동작하는 코드라서 MEDIUM 이하로 매겨지고, `auto`에서 버려지면 사람의 검수로 넘어간다.

| 태그 | 처리 |
|------|------|
| reinvent · rule · naming | `existing`이 가리키는 곳을 Read 1회로 확인한다. 사실이면 기존 방법으로 교체하고 신설한 것을 지운다 (이름은 참조하는 곳까지 함께 바꾼다). 사실이 아니면 버린다. 공개 API 계약이나 DB 컬럼처럼 외부에서 보이는 이름이면 적용하지 않고 완료 보고에 남긴다 |
| unplanned | 적용하지 않는다. 완료 보고에 "플랜에 없던 신설"로 나열한다 |

적용한 항목이 하나라도 있으면 [Retry Log](../SKILL.md#retry-log)에 `at: "codeFix"`, `cause: "convention"`으로 한 줄을 남긴다.

`cuts`와 `deviations`는 한 번에 모아 적용한다. 같은 대상을 두 렌즈가 모두 지적했으면 `deviations`의 `replacement`를 따른다. 적용은 1회만 한다. 적용했으면 `implVerifiedClean = false`로 기록하고 §1 검증을 다시 실행한다. `attempts.codeFix`는 소모하지 않는다 (CRITICAL 해소 예산을 삭제·교체 작업이 쓰면 안 된다). 다시 돌린 리뷰에서 나온 `cuts`와 `deviations`는 적용하지 않는다.

### 2d. 리뷰 동선 보관

`code-reviewer`의 `focus`·`mechanical`은 PR 본문에 쓴다 (main 모드는 PR이 없으므로 쓰지 않는다). 리뷰를 다시 돌렸으면 줄 번호가 바뀌었으므로 마지막 결과를 쓴다. 나눠서 실행했으면 `focus`는 중요도 순 상위 5개만 남기고, `mechanical`은 같은 패턴끼리 줄 수를 합친다.

## 3. UI 캡처 (화면이 바뀌었을 때만)

`projectType`이 `frontend`/`fullstack`이고 변경 파일에 화면 파일(`.tsx`·`.jsx`·`.vue`·`.svelte`·`.astro`, 스타일시트, 템플릿)이 있을 때만 수행한다. UI 작업은 코드 설명만으로 결과를 확인할 수 없으므로 fast에서도 생략하지 않는다.

1. 검증과 코드 리뷰 수정이 모두 끝난 뒤의 최종 상태를 찍는다.
2. 플랜과 변경 파일에서 대상 화면의 라우트를 도출한다. 핵심 화면 우선으로 최대 3장, 라우트를 특정할 수 없으면 진입 화면 1장.
3. `run` 스킬로 앱을 띄워 스크린샷한다. 저장 경로: `plans/shots/{identifier}-{화면}.png`.
4. 실패하면 한 번 재시도하고, 그래도 안 되면 사유를 완료 보고에 한 줄로 남기고 넘어간다. 캡처 실패는 STOP 사유가 아니다.

이미지는 완료 보고에서 SendUserFile로 한 번에 첨부한다. `gated`는 Gate 3 요약에 함께 보여줘도 된다.

## Gate 3: Ship

- `auto`: 요약 없이 commit → push → PR 생성까지 실행한다. 최종 diff에 [Escalation](../SKILL.md#escalation) 2~4번(데이터 손실·비가역 변경, 보안 민감, 호환성 파괴)에 해당하는 변경이 실제로 있으면 멈추고 묻는다. 한도 초과(6번)는 앞 단계에서 이미 멈췄어야 한다.
- `gated`: 아래를 출력하고 승인받는다.
  - 검증 결과 (lint/build/test)
  - 코드 리뷰 결과 요약
  - 커밋 구성: 그룹별 파일 목록과 커밋 메시지 (fast는 단일 커밋)
  - main 모드: "현재 브랜치에 직접 커밋됩니다. push는 하지 않습니다" / worktree 모드: 생성될 PR의 제목과 타겟 브랜치

통과하면 `gates.finish = true`를 기록한다.

## 4. Commit

### 4a. 커밋 그룹

fast는 나누지 않고 단일 커밋으로 끝낸다.

normal은 리뷰어가 커밋별로 읽을 수 있게 읽는 순서(의존성 순)로 나눈다. impl의 Workflow 반환값(`phases[].results[].files`)이 있으면 출발점으로 쓰고, 없으면 §2a의 변경 파일 목록에서 그룹핑한다.

| 순서 | 그룹 | 포함 |
|------|------|------|
| 1 | 스키마·마이그레이션 | 마이그레이션 파일, 엔티티·스키마 정의 (있을 때만) |
| 2 | 핵심 구현 | 도메인 로직 → 그것을 노출하는 계층 |
| 3 | 테스트 | E2E·유닛 테스트 |

- 그룹이 1개로 수렴하면 커밋 1개로 끝낸다. 최대 4개.
- 커밋별 green은 보장하지 않는다. 분할의 목적은 bisect가 아니라 리뷰 동선이고, 최종 상태는 §1에서 검증됐다.

### 4b. 스테이징과 커밋

```bash
git add {그룹 파일들을 개별 지정}
git commit -m "$(cat <<'EOF'
{type}({scope}): {description}
EOF
)"

git status --porcelain
```

- `git add -A`를 쓰지 않는다. 그룹 경계가 무너지고 `plans/` 파일이 섞인다. `plans/` 아래 파일은 어느 커밋에도 넣지 않는다.
- 마지막 `git status --porcelain`에 `plans/` 외의 변경이 남아 있으면 누락이다.
- 커밋 메시지는 [git-commit.md](../../../rules/common/git-commit.md)를 따른다. `Co-Authored-By: Claude ...` 같은 AI 트레일러는 넣지 않는다.

## 5. Ship

**main 모드**: push하지 않는다. `currentPhase = "completed"`를 기록한다.

**worktree 모드**:

```bash
git push -u origin {branchName}
gh pr create --base {baseBranch} --assignee @me --title "{제목}" --body "$(cat <<'EOF'
{본문}
EOF
)"
```

- 제목과 본문은 [pull-request.md](../../../rules/common/pull-request.md)를 따른다. `--assignee @me`는 PR 작성자가 자신을 reviewer로 요청할 수 없어서 알림을 받기 위한 것이다.
- 본문의 리뷰 포인트는 §2d에서 보관한 값을 그대로 옮긴다. 변경 파일을 전부 읽은 리뷰어의 판단이므로 여기서 새로 판단하지 않는다.
  - 집중해서 볼 곳: `` `{focus[].file}:{focus[].lines}` — {focus[].why} ``
  - 기계적 변경: `` `{mechanical[].files}` ({mechanical[].lines}줄) — {mechanical[].note} ``
- PR 생성 후 `pullRequest.url`·`pullRequest.number`, `currentPhase = "completed"`를 기록한다.

## 6. 마무리 기록

1. **테스트 DB 삭제**: `testDatabase.name`이 있으면 [test-db-isolation.md](../references/test-db-isolation.md#cleanup-자동)의 Cleanup을 수행하고 `testDatabase = null`로 기록한다. 실패해도 진행하고 결과만 보고한다.
2. **실행 기록**: 이 워크플로우의 재작업 이력을 한 줄로 남긴다 ([Retry Log](../SKILL.md#retry-log)). state의 값을 채워 아래 형태 그대로 실행한다.

   ```bash
   cat <<'EOF' >> ~/.claude/orchestrate-runs.jsonl
   {"identifier":"{identifier}","speed":"{speed}","retries":{state의 retries 배열을 한 줄 JSON으로},"completedAt":"{timestamp}"}
   EOF
   ```

## 7. 완료 보고

`auto`에서는 이것이 워크플로우 전체의 유일한 완료 발화다 ([Output Discipline](../SKILL.md#output-discipline)). 중간에 미뤄둔 정보를 여기에 모은다.

1. **Ship 결과**: worktree 모드는 PR URL·제목·브랜치명 / main 모드는 커밋 해시와 "push는 직접 실행하세요: `git push origin {현재 브랜치}`"
2. **검증**: lint/build/test 결과
3. **UI 캡처** (수행했을 때): SendUserFile로 첨부하고 각 장이 어떤 화면인지 한 줄씩. 실패했으면 사유 한 줄
4. **테스트 DB** (있었을 때): 삭제한 DB 이름과 결과
5. **참고사항** (있을 때만): fast로 생략한 단계, 미해결 MEDIUM/LOW와 "미확인" findings, 보류한 ponytail cut, 재작업이 있었으면 `retries`의 원인 요약
6. **컨벤션** (있을 때만): 플랜에 없던 신설(`unplanned`과 적용하지 않은 일탈)을 `file:line`과 함께 나열한다. 고친 일탈 중 `conventionsFile`에 행이 없는 것은 추가할 행(`| 작업 | 유일한 방법 | 금지 예시 |`)의 형태로 제안하고, lint 규칙으로 옮길 수 있으면 그렇게 표시한다 ([Conventions](../SKILL.md#conventions)). 파일은 직접 고치지 않는다
7. **정리 안내**: `/orchestrate --only cleanup`으로 worktree·브랜치·plan·state·테스트 DB를 정리할 수 있다. worktree 모드는 PR merge 후를 권한다. 채택한 worktree(`worktreeCreated = false`)는 worktree와 브랜치가 남고 파일과 테스트 DB만 정리된다

## 완료 조건

- 검증 전체 통과 (fast도 이 phase에서 1회 실행됨)
- 네 리뷰어의 리뷰가 끝났고 확인된 CRITICAL/HIGH가 해소됐다. 확인된 컨벤션 일탈은 교체했거나 완료 보고에 올렸다
- 커밋에 `plans/` 파일과 AI 트레일러가 없고, `plans/` 외 미커밋 변경이 남지 않았다
- worktree 모드: PR이 생성됐고 본문에 리뷰 포인트가 있다 (작고 자명한 변경이면 생략 가능) / main 모드: push하지 않았다
- state가 `currentPhase = "completed"`이고, 테스트 DB가 삭제됐고, 실행 기록이 남았다
