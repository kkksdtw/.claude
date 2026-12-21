---
description: Start orchestrate workflow. Requirements Q&A → workspace setup → plan writing.
---

# Start Orchestrate

요구사항을 확정하고, workspace를 준비하고, 워커가 한 번에 구현할 수 있는 플랜을 쓴다.

## 0. 기존 워크플로우 확인

1. 현재 repo에서 Glob `plans/*.state.json`. worktree 모드면 `git worktree list`로 같은 identifier의 worktree도 본다.
2. 같거나 비슷한 identifier의 state가 있으면 AskUserQuestion으로 이어서 할지 새로 시작할지 묻는다. 이어서 하면 state의 `currentPhase`로 재개하고, 새로 시작하면 기존 state 파일을 지우고 계속한다.
3. `currentPhase ≠ "completed"`인 워크플로우가 이미 2개 이상이면 경고하고 순차 실행을 권한다 ([Concurrency](../SKILL.md#concurrency)). 다른 worktree·repo의 세션은 감지할 수 없으므로 AskUserQuestion으로 한 번 확인한다.

## 1. Speed 확정

`--fast`가 있으면 `speed = "fast"`, 없으면 `"normal"`이다 ([Speed](../SKILL.md#speed)). 이후 단계의 분량을 정하므로 Q&A 전에 확정한다.

fast인데 요청이 아래에 해당하면 한 줄로 경고하고 AskUserQuestion으로 확인한다. 사용자가 그대로 진행을 택하면 fast로 계속한다.

- 스키마 마이그레이션, auth·authz 변경, 외부 API 계약 변경: 플랜 리뷰가 실제로 값을 하는 영역이다
- 요구사항이 애매해 해석이 갈림: 잘못된 플랜으로 직행하면 fast가 오히려 느리다

## 2. Requirements Q&A

구현에 필요한 최소한의 요구사항을 확보한다. AskUserQuestion으로 한 번에 1~3개씩, normal 최대 2라운드 / fast 최대 1라운드 묻는다.

| 프로젝트 타입 | 확인 항목 |
|---------------|-----------|
| Backend API | endpoint spec (method, path, request/response), validation rules, error scenarios |
| Frontend UI | 컴포넌트 구조, 상태 관리, UX 요구사항 |
| Fullstack | API contract + 화면 흐름 |
| 공통 | 목적과 사용자 가치, 외부 서비스 연동 여부 |

**경계 사례는 예시로 묻는다.** "validation 규칙이 무엇인가요?"보다 "만료된 쿠폰으로 요청하면 400인가요, 빈 목록인가요?"가 해석의 여지를 더 많이 줄인다. 재작업은 대개 정상 경로가 아니라 경계에서 나오므로, 질문 예산은 해석이 갈리는 경계 사례에 먼저 쓴다. 여기서 받은 답은 플랜의 수락 예시가 되고 워커의 테스트가 된다.

- 사용자가 "진행해" 같은 종료 의사를 밝히거나 필요한 항목이 확인되면 끝낸다. 답이 짧아도 추론할 수 있으면 다시 묻지 않는다.
- 필수 스펙이 없거나 해석이 갈리는 항목은 `auto`·fast에서도 묻는다 ([Escalation](../SKILL.md#escalation) 1번). fast는 라운드 수만 줄인다.

## 3. Identifier

feature 요약에서 kebab-case slug를 만든다 (예: `voucher-notification`). state·plan 파일명에 쓰고, worktree를 새로 만들 때는 브랜치명도 된다.

## 4. Workspace Setup

`--main`이면 main 모드, 아니면 worktree 모드다. `autonomy`는 worktree 모드이고 `--gated`가 없을 때만 `auto`, 나머지는 `gated`다 ([Modes](../SKILL.md#modes)).

### main 모드

워크스페이스를 만들지 않고 현재 체크아웃에서 개발한다.

```bash
WORK_PATH=$(git rev-parse --show-toplevel)
git status --porcelain
```

- 기록할 값: `workspace = "main"`, `branchName = null`, `workPath = WORK_PATH`, `worktreeCreated = false`, `autonomy = "gated"`
- "main 모드는 게이트 승인 방식으로 진행합니다. 무인 진행(→ PR)이 필요하면 `--main` 없이 실행하세요"를 한 줄로 안내한다.
- working tree에 기존 변경이 있으면 알리고 진행 여부를 확인한다. orchestrate의 변경과 섞이면 커밋 범위가 오염된다.

### worktree 모드

이미 linked worktree 안에서 실행했는지 먼저 본다. 안이면 중첩을 피하려고 새로 만들지 않고 채택한다.

```bash
CURRENT_TOP=$(git rev-parse --show-toplevel)
MAIN_TOP=$(git worktree list | head -1 | awk '{print $1}')
[ "$CURRENT_TOP" != "$MAIN_TOP" ] && echo "ADOPT" || echo "CREATE"
```

#### ADOPT: 현재 worktree 채택

현재 worktree와 현재 브랜치를 그대로 쓴다. identifier로 브랜치를 만들지 않는다.

```bash
WORK_PATH="$CURRENT_TOP"
BRANCH_NAME=$(git branch --show-current)
DEFAULT_BRANCH=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')
DEFAULT_BRANCH=${DEFAULT_BRANCH:-main}
```

- 기록할 값: `workspace = "worktree"`, `branchName = $BRANCH_NAME`, `workPath = $WORK_PATH`, `worktreeCreated = false`, `baseBranch = $DEFAULT_BRANCH`
- `BRANCH_NAME`이 비어 있으면(detached HEAD) STOP: "현재 worktree가 detached HEAD입니다. feature 브랜치를 체크아웃한 뒤 다시 실행하세요."
- `BRANCH_NAME == DEFAULT_BRANCH`면 자율 커밋이 base 브랜치에 쌓인다 ([safety.md](../../../rules/devops/safety.md) §4). AskUserQuestion으로 "① 다른 feature 브랜치를 만들어 진행 / ② `gated`로 이 브랜치에서 진행 / ③ 중단" 중에서 선택받는다.

#### CREATE: 새 worktree 생성

```bash
git gtr list 2>/dev/null && echo "GTR_AVAILABLE" || echo "GTR_NOT_AVAILABLE"
```

`GTR_NOT_AVAILABLE`이면 STOP: "gtr(git-worktree-runner)이 설치되어 있지 않습니다. 설치 후 다시 실행하거나 `--main`으로 진행하세요."

```bash
BRANCH_NAME="{identifier}"
git gtr new "$BRANCH_NAME"
WORK_PATH=$(git worktree list | grep "$BRANCH_NAME" | awk '{print $1}')
cd "$WORK_PATH"
[ "$(git branch --show-current)" = "$BRANCH_NAME" ] || echo "ERROR: worktree 진입 실패"
```

- 기록할 값: `workspace = "worktree"`, `branchName = $BRANCH_NAME`, `workPath = $WORK_PATH`, `worktreeCreated = true`
- `.gtrconfig`의 `[copy]`(`.env` 복사)와 `[hooks] postCreate`(의존성 설치 등)는 gtr이 실행하므로 따로 하지 않는다.
- 진입과 브랜치 일치를 확인한 뒤 다음으로 간다. 이후 작업은 모두 worktree 안에서 한다.
- 같은 브랜치의 worktree가 이미 있으면 AskUserQuestion으로 그것을 쓸지 묻는다. 쓰면 그 경로로 cd하고 `worktreeCreated = false`로 기록한다. 쓰지 않으면 STOP.

## 5. Project Context + State

workPath에서 `mkdir -p plans/` 후 진행한다.

### Project Context 추출

프로젝트 CLAUDE.md는 이미 컨텍스트에 있다. 거기서 아래를 뽑는다.

1. **projectType**: `backend` / `frontend` / `fullstack`. CLAUDE.md로 판별이 안 되면 루트 파일(`nest-cli.json`, `next.config.*` 등)로 보고, 그래도 안 되면 묻는다.
2. **techStack**: 프레임워크 / 언어 (예: `"NestJS / TypeScript"`).
3. **commands**: lint·build·test 명령. 모노레포면 작업 대상 패키지의 CLAUDE.md에서 뽑는다. 찾지 못하면 묻는다.
4. **baseBranch**: ADOPT에서 구했으면 그 값, 아니면 `git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@'`. 출력이 없으면 `main`.
5. **patternAnchors**: 이번 작업과 같은 형태로 이미 구현된 기존 코드 3~5개.

   구현 워커의 소요 시간은 파일 수보다 "이 프로젝트에서는 이걸 어떻게 쓰는지 찾는 고정비"가 지배한다 (실측: 워커당 약 12분). 워커마다 같은 탐색을 반복하므로 여기서 한 번 찾아두면 그 비용이 워커 수만큼 줄어든다.

   - 요구사항의 축(예: 목록 조회 / 등록·수정 / 엑셀 처리)마다 가장 가까운 기존 구현 하나를 Glob/Grep으로 찾는다.
   - 워커가 읽고 그대로 따라 할 대표 파일을 고른다. 보통 use case 1개 + repository 1개 + 테스트 1개면 충분하다.
   - 경로마다 무엇의 기준인지 한 줄을 붙인다. 경로만 주면 왜 읽는지 몰라 다시 탐색한다.
   - 예: `{ "path": "src/coupon/application/list.usecase.ts", "role": "목록 조회 + 페이지네이션 기준" }`
   - 앵커는 구조뿐 아니라 이름 형식의 기준이기도 하다. 새로 만들 파일과 같은 계층의 파일을 고른다.
   - 선례가 없는 영역이면 빈 배열로 두고 플랜에 "선례 없음"이라고 적는다. 비슷하지 않은 파일을 억지로 넣지 않는다: 잘못된 앵커는 탐색보다 나쁘다.

6. **conventionsFile**: `docs/conventions.md`의 절대 경로 ([Conventions](../SKILL.md#conventions)). 모노레포면 작업 대상 패키지에서 먼저 찾고 없으면 루트에서 찾는다. 없으면 null로 두고 만들지 않는다. 있으면 플랜을 쓰기 전에 Read한다.

### State JSON

`plans/{identifier}.state.json`을 플랜 markdown보다 먼저 쓴다. 모든 필드를 채운다.

```jsonc
{
  "identifier": "{slug}",
  "workspace": "{main | worktree}",
  "branchName": "{생성: identifier / 채택: 현재 브랜치 / main 모드: null}",
  "worktreeCreated": "{생성: true / 채택·main 모드: false (boolean으로 기록)}",
  "baseBranch": "{감지한 값}",

  "workPath": "{절대 경로}",
  "planFile": "{workPath}/plans/{identifier}.md",

  "projectType": "{backend | frontend | fullstack}",
  "techStack": "{프레임워크 / 언어}",
  "commands": { "lint": "...", "build": "...", "test": "..." },
  "patternAnchors": [
    { "path": "{기존 구현 경로}", "role": "{무엇의 기준인지 한 줄}" }
  ],

  "conventionsFile": "{절대 경로 또는 null}",

  "currentPhase": "start",
  "autonomy": "{auto | gated}",
  "speed": "{normal | fast}",
  "gates": { "plan": false, "review": false, "finish": false },

  "expertReviews": {},
  "attempts": { "planFix": 0, "implVerify": 0, "codeFix": 0, "doneVerify": 0 },
  "retries": [],

  "testDatabase": { "name": null, "template": null, "type": null, "migrate": null },

  "verification": { "lint": null, "build": null, "test": null, "lastRunAt": null },
  "implVerifiedClean": false,

  "pullRequest": { "url": null, "number": null },

  "createdAt": "{date -u +%Y-%m-%dT%H:%M:%SZ}",
  "updatedAt": "{같은 형식}"
}
```

- `gates.review`는 fast에서 `"skipped"`가 된다 (Gate 1 통과 시 기록).
- `testDatabase`에는 URL 필드를 두지 않는다. credential이 디스크에 남는다. 필드 의미: [test-db-isolation.md](../references/test-db-isolation.md).
- `retries`: [Retry Log](../SKILL.md#retry-log). `implVerifiedClean`: [Verification Loop](../SKILL.md#verification-loop).

## 6. Plan Markdown

`plans/{identifier}.md`를 쓴다. 이 문서는 리뷰어와 구현 워커가 읽는 유일한 설계 자료다.

| 섹션 | 내용 |
|------|------|
| Requirements | **목표**(무엇을 왜), **비목표**(이번에 하지 않는 것), **수락 예시**(`입력·상태 → 기대 결과` 목록) |
| Affected Layers | CLAUDE.md의 아키텍처 기준으로 건드리는 레이어. fast는 생략한다 |
| Implementation Phases | phase별 작업 항목, 병렬/순차 표시, 워커 배정 테이블. impl phase가 이 헤딩명으로 섹션을 찾으므로 그대로 쓴다 |
| New Surface | 작업 항목이 요구하는 기능 코드 외에 새로 생기는 것의 목록: 공용 함수·helper·wrapper, 새 추상화(base class·decorator·인터페이스), 새 의존성, 기존에 없던 디렉토리나 파일 종류. 항목마다 이름, 담당 워커, 기존 방법으로 안 되는 이유를 적는다. 없으면 "없음"이고, 없는 것이 보통이다 |
| Risk Assessment | 주의할 점, 의존성, 잠재 이슈. 없으면 "없음" |
| Status | `Plan ready` |

수락 예시는 Q&A에서 확정한 경계 사례와 정상 경로를 구체적인 값으로 적는다. 워커와 리뷰어가 "맞게 구현됐는가"를 판단하는 기준이 이것 하나다.

```
- 유효한 쿠폰 코드로 POST /coupons/redeem → 200, 잔액 차감
- 만료된 쿠폰 코드 → 400 { code: "COUPON_EXPIRED" }
- 같은 쿠폰을 동시에 두 번 요청 → 한 건만 성공
```

경로·모드 같은 메타데이터는 state에 있으므로 플랜에 다시 적지 않는다.

### Implementation Phases 작성 규칙

**1. 만들지 않고 끝나는지 먼저 본다.**

- 요구사항에서 요청되지 않은 항목을 뺀다: 추측성 확장, "나중에 필요할" 설정·추상화.
- `patternAnchors`의 기존 구현을 확장·재사용해서 끝나면 새 파일을 만들지 않는다.
- 공용 함수·helper·추상화·의존성을 새로 만들려는 항목마다 프레임워크, 기존 코드, `conventionsFile`에 같은 일을 하는 방법이 있는지 Grep으로 확인한다. 있으면 그 방법을 작업 항목에 이름으로 적는다 (예: "환경변수는 `ConfigService.getOrThrow`로 읽는다"). 없을 때만 New Surface에 올린다. 워커는 New Surface에 없는 것을 만들지 않으므로 ([Design Principles](../SKILL.md#design-principles) 4번), 필요한 신설이 여기서 빠지면 워커가 막힌다.
- 새 파일명과 주요 식별자는 같은 계층의 기존 이름 형식에 맞춰 플랜에서 정한다. 이름을 워커의 판단에 맡기면 워커마다 형식이 달라진다.

남은 일로 phase와 워커 수를 정한다. phase 1개에 워커 1명도 정답이다. 한 파일 확장으로 끝나는 일에 워커를 3명 붙이면 파악 고정비만 3배가 된다.

**2. 워커 간 접점을 선행 phase에서 고정한다.**

같은 phase의 워커 둘 이상이 공유하는 타입·DTO·인터페이스 시그니처·이벤트 payload가 있으면, 그 정의만 만드는 순차 phase를 앞에 둔다 (워커 1명). 이후 워커는 그 파일을 읽기 전용 계약으로 받는다. 병렬 워커가 각자 접점을 추측하면 한쪽은 `userId`를 기대하고 다른 쪽은 `id`를 만든다.

- 워커가 1명이거나 공유하는 정의가 없으면 이 phase를 만들지 않는다.
- module registration 같은 공유 파일의 수정은 마지막 순차 phase의 워커 1명에게 맡긴다.

**3. 배정은 크기로 맞춘다.**

phase 안의 워커는 동시에 출발하고, 가장 느린 하나가 끝나야 다음 phase로 간다. 배정이 기울면 먼저 끝난 워커가 그만큼 논다 (실측: 8 : 23 : 35파일 배분에서 최소 담당 워커가 12분 37초 유휴).

- 최대 / 최소 예상 파일 수 ≤ 2배. 넘으면 가장 큰 배정을 이미 파일이 분리된 경계(read/write repository, 조회/변경 use case 등)로 쪼갠다. 그런 경계가 없으면 쪼개지 않는다: 충돌 처리 비용이 절약분보다 크다.
- 워커당 18파일 상한.
- phase당 5명까지. 워커마다 파악 고정비가 붙어 6명 이상은 벽시계가 더 줄지 않는다. 더 크면 phase를 나눈다.
- 워커 간 담당 파일이 겹치지 않게 한다.

**4. 워커마다 검증 명령을 정한다.**

워커가 보고 전에 스스로 실행해 통과시킬 명령이다 ([Design Principles](../SKILL.md#design-principles) 1번). 담당 범위만 확인하는 명령을 `commands`에서 좁혀 만든다: 담당 경로의 타입체크, lint, 단위 테스트.

- 병렬 워커는 같은 workPath에서 동시에 실행되므로 공유 자원을 쓰는 명령을 주지 않는다: 전체 build, DB가 필요한 테스트. 이런 검증은 impl의 통합 검증이 맡는다.
- 수락 예시마다 그것을 테스트로 옮길 워커를 정해 작업 항목에 적는다.
- 프로젝트에 적절한 명령이 없으면 "없음"으로 적는다. 억지로 만들지 않는다.

**5. 모델은 기본값을 쓰고, 필요한 워커만 올린다.**

기본은 `sonnet`이다. 동시성·트랜잭션 경계·금액 계산·권한 판정처럼 틀려도 테스트가 잡기 어려운 영역을 맡은 워커만 `fable`로 적는다 ([Models](../SKILL.md#models)). 해당하는 워커가 없는 것이 보통이다.

**배정 테이블** (phase마다):

| 워커 | 담당 파일 범위 | 예상 파일 | 참조 앵커 | 검증 명령 | 모델 |
|------|----------------|-----------|-----------|-----------|------|
| A1 | `src/coupon/domain/**` | 6 | `list.usecase.ts` | `pnpm tsc --noEmit && pnpm vitest run src/coupon/domain` | sonnet |

`patternAnchors`를 워커별로 나눠 "참조 앵커"에 적는다. impl phase가 이 매핑을 워커 프롬프트에 그대로 넣는다. 앵커가 없는 워커는 비워둔다.

## 7. Gate 1: Plan Confirmation

- `auto`: [Escalation](../SKILL.md#escalation)에 해당하지 않으면 발화 없이 통과한다.
- `gated`: 플랜의 핵심과 New Surface 목록을 요약해 출력하고 AskUserQuestion으로 승인받는다. 수정 요청이 오면 반영하고 다시 확인한다.

통과하면 기록한다.

| speed | 기록 | 다음 |
|-------|------|------|
| normal | `gates.plan = true`, `currentPhase = "review"` | review |
| fast | `gates.plan = true`, `gates.review = "skipped"`, `currentPhase = "impl"` | impl (`review.md`를 읽지 않는다) |

## 완료 조건

- 요구사항이 목표·비목표·수락 예시로 정리됐다
- workspace에 진입했고 (worktree면 브랜치 일치 확인) state의 모든 필드가 채워졌다
- 플랜의 Implementation Phases에 워커별 담당 범위·검증 명령이 있고, 공유 접점이 있으면 선행 phase가 있다
- 새로 만드는 공용 요소가 전부 New Surface에 있고, 각각 기존 방법이 없음을 확인했다
- Gate 1 통과가 state에 기록됐다
