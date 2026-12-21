---
description: Implement with parallel agents. Plan-based layer development with verification.
---

# Parallel Agent Implementation

플랜의 phase 순서대로 워커를 실행한다. phase 사이는 순차, phase 안은 병렬이다.

## 0. State Guard

[State Guard](../SKILL.md#state-guard)를 수행한다 (`currentPhase = "impl"`).

## 1. Load Plan

`planFile`을 Read하고 **Implementation Phases** 섹션에서 phase 구조와 워커 배정 테이블을 가져온다. phase 구조는 플랜을 그대로 따른다. 섹션이나 배정 테이블이 없으면 사용자에게 확인한다.

## 2. Worker Prompt

워커마다 아래 템플릿을 채운다. 워커는 이 프롬프트와 자기가 읽는 파일만 안다.

```
{workPath}에서 아래 작업을 구현하세요. 파일은 이 디렉토리 안에서만 만들고 고칩니다.

- 기술 스택: {techStack}
- 프로젝트 규칙: {workPath}/CLAUDE.md
- 컨벤션: {conventionsFile} (이 프로젝트에서 정해진 방법입니다. 구현 전에 읽고 그대로 따르세요)

## 이 작업의 목적
{플랜 Requirements의 목표와 비목표를 그대로 복사}

## 맡은 작업
{이 워커에 배정된 작업 항목}

담당 파일 범위: {배정 테이블의 담당 파일 범위}

새로 만들어도 되는 것: {플랜 New Surface 중 이 워커의 항목. 없으면 "없음"}
이 목록에 없는 공용 함수·helper·wrapper·추상화·의존성은 만들지 마세요. 프레임워크와 기존 코드가 이미 제공하는 방법을 그대로 쓰세요. 파일명과 식별자는 같은 디렉토리에 있는 기존 이름의 형식을 따르세요. 이 프로젝트의 코드는 사람이 전부 검수하므로, 기존에 없던 방식이 하나 늘어날 때마다 검수할 것이 늘어납니다. 그래도 새로 만들어야 했다면 보고의 introduced에 이름과 이유를 적으세요.

충족해야 하는 수락 예시:
{플랜의 수락 예시 중 이 워커의 작업에 해당하는 것. 테스트로 옮길 예시는 그렇게 표시}

주의할 점: {플랜 Risk Assessment 중 이 워커에 해당하는 것. 없으면 이 줄 삭제}

## 고정된 계약 (읽기 전용)
앞 단계에서 확정된 정의입니다. 이 타입과 시그니처에 맞춰 구현하세요.
{선행 phase가 만든 계약 파일 경로}
바꿔야 한다고 판단되면 고치지 말고 보고의 blockers에 이유를 적으세요. 다른 워커가 같은 정의에 맞춰 작업하고 있습니다.

## 참조 패턴
이 프로젝트에서 같은 일을 이미 하고 있는 코드입니다. 구현 전에 읽으세요.
{이 워커의 참조 앵커를 "- {path}: {role}" 형태로 나열}
이 코드를 확장·재사용해서 끝나면 새 파일을 만들지 말고 기존 코드를 고치세요. 새로 써야 하면 이 코드의 구조·네이밍·에러 처리를 따르세요. 참조 패턴으로 답이 나오지 않는 부분만 추가로 탐색하세요. 패턴을 처음부터 찾는 광역 탐색이 이 작업 시간의 대부분을 차지합니다.

## 다른 워커
같은 디렉토리에서 다른 워커가 동시에 작업합니다. 아래 파일은 수정하지 마세요.
{다른 워커의 담당 파일 범위}

## 완료 기준
보고 전에 아래 명령을 실행해 담당 파일에 에러가 없는 것을 확인하세요.
{배정 테이블의 검증 명령}
- 다른 워커가 작업 중인 파일에서 나는 에러는 고치지 말고 넘어가세요.
- 담당 파일의 에러를 해결하지 못했으면 checkPassed를 false로 보고하고 blockers에 이유를 적으세요. 통과하지 못한 것을 통과로 보고하면 뒤 단계 전체가 그 위에 쌓입니다.
- 이 완료 기준과 수락 예시는 "최소한으로 만들라"는 다른 지침보다 우선합니다.
```

절을 빼는 경우:

| 경우 | 처리 |
|------|------|
| state의 `conventionsFile`이 null이다 | "컨벤션" 줄을 뺀다 |
| 이전 형식의 플랜이라 New Surface 섹션이 없다 | "새로 만들어도 되는 것"을 "없음"으로 채운다 |
| 선행 계약 phase가 없다, 또는 이 워커가 계약을 만드는 워커다 | "고정된 계약" 절을 뺀다 |
| 이 워커에 배정된 앵커가 없다 (선례 없음, 또는 state에 `patternAnchors`가 없음) | "참조 패턴" 절을 빼고 `기존 프로젝트의 관례를 먼저 찾아 읽고, 재사용·확장으로 끝나면 기존 코드를 고치세요.`를 넣는다. 관련 없는 파일로 채우지 않는다 |
| phase에 워커가 1명이다 | "다른 워커" 절을 뺀다 |
| 검증 명령이 "없음"이거나 이전 형식의 플랜이라 검증 명령 열이 없다 | "완료 기준"의 명령 줄을 `구현한 코드를 다시 읽고 수락 예시를 하나씩 대조하세요.`로 바꾼다 |

ponytail 규칙은 프롬프트에 복사하지 않는다. ponytail 플러그인의 `SubagentStart` 훅이 Task·Workflow 워커 모두에 주입한다 (Workflow 경로는 2026-08-20 실측 확인). 사본을 두면 플러그인이 갱신될 때 어긋난다.

## 3. Launch

Workflow 도구로 실행한다 (phase 간 barrier와 resume이 필요하다). 이 스킬의 지시에 의한 호출이므로 multi-agent orchestration opt-in 조건을 충족한다. Workflow를 쓸 수 없거나 거부되면 Task fallback을 쓴다.

### Workflow

아래 스크립트를 그대로 복사하고 `phases` 데이터 블록만 채운다. 블록에는 순수 리터럴만 넣는다: 프롬프트는 보간(`${`) 없는 정적 백틱 문자열로 감싼다. 이유와 전체 규칙: [workflow-authoring.md](../references/workflow-authoring.md).

```javascript
export const meta = {
  name: 'orchestrate-impl',
  description: '플랜 phase 순서대로 구현: phase 간 순차, phase 내 병렬',
}

// ▼▼▼ FILL: 이 블록만 채운다 (순수 리터럴) ▼▼▼
const phases = [
  {
    name: 'A',
    agents: [
      { area: 'contract', model: 'sonnet', prompt: `{2의 템플릿을 채운 전문}` },
    ],
  },
  {
    name: 'B',
    agents: [
      { area: 'domain', model: 'sonnet', prompt: `...` },
      { area: 'infra', model: 'sonnet', prompt: `...` },
    ],
  },
]
// ▲▲▲ FILL 끝: 아래는 수정하지 않는다 ▲▲▲

const REPORT = {
  type: 'object',
  required: ['files', 'summary', 'checkPassed', 'blockers', 'introduced'],
  properties: {
    files: { type: 'array', items: { type: 'string' } },
    summary: { type: 'string' },
    checkPassed: { type: 'boolean' },
    blockers: { type: 'array', items: { type: 'string' } },
    introduced: { type: 'array', items: { type: 'string' } },
  },
}
const NO_REPORT = { files: [], summary: '', checkPassed: false, blockers: ['보고 없음'], introduced: [] }
const done = []
let stoppedAfter = null
for (const p of phases) {
  log('Phase ' + p.name + ': agents ' + p.agents.length)
  const reports = await parallel(p.agents.map(a => () =>
    agent(a.prompt, { label: 'impl:' + a.area, phase: p.name, schema: REPORT, model: a.model || 'sonnet' })
      .then(r => ({ area: a.area, ...(r || NO_REPORT) }))
  ))
  done.push({ phase: p.name, results: reports })
  if (reports.some(r => !r.checkPassed || r.blockers.length)) {
    stoppedAfter = p.name
    break
  }
}
const all = done.flatMap(d => d.results)
return {
  phases: done,
  files: all.flatMap(r => r.files),
  unresolved: all.filter(r => !r.checkPassed || r.blockers.length),
  introduced: all.flatMap(r => r.introduced || []),
  stoppedAfter,
}
```

- `model`은 배정 테이블의 값이다 ([Models](../SKILL.md#models)). 이전 형식의 플랜이라 모델 열이 없으면 `sonnet`으로 채운다.
- 워커들은 같은 workPath에서 작업한다. 담당 파일이 겹치지 않으므로 worktree isolation은 쓰지 않는다.
- 스크립트는 워커가 미해결을 보고했거나 보고 없이 끝난 phase에서 멈춘다. 깨진 phase 위에 다음 phase를 쌓지 않기 위해서다. 보고가 없는 워커는 `blockers: ['보고 없음']`으로 `unresolved`에 들어간다.

### Task fallback

phase 순서대로, 각 phase의 워커를 한 메시지에서 동시에 Task(`subagent_type: "general-purpose"`, 모델은 배정 테이블의 값)로 실행하고 턴을 끝낸다 ([Waiting for Agents](../SKILL.md#waiting-for-agents)). 프롬프트 끝에 위 REPORT와 같은 필드의 JSON 출력 형식을 붙인다. phase의 모든 워커가 끝나면 그 phase의 보고 중 `checkPassed`가 false이거나 `blockers`가 있거나 보고가 없는 워커를 `unresolved`로 보고 §4의 1~3을 수행한 뒤 다음 phase를 시작한다.

## 4. 워커 보고 처리

`unresolved`가 비어 있으면 §5로 간다. 아니면 메인 세션이 직접 해소한다.

1. 미해결 워커의 `blockers`와 담당 파일을 읽고 원인을 판단해 수정한다. 계약 변경 요청이면 계약 파일과 그것을 쓰는 쪽을 함께 고친다.
2. 그 워커의 검증 명령을 실행해 통과를 확인한다.
3. [Retry Log](../SKILL.md#retry-log)에 `at: "implReport"`로 원인을 남긴다.
4. `stoppedAfter` 뒤에 남은 phase가 있으면 남은 phase만 담아 §3을 다시 실행한다.

`blockers`가 '보고 없음'인 워커는 담당 파일 상태를 확인하고 남은 작업을 직접 마친다.

메인 세션이 미해결 항목을 직접 해소하지 못하면(검증 명령이 수정 2회 뒤에도 통과하지 않음) STOP하고 보고한다. 다음 phase를 그 위에 실행하지 않는다.

`introduced`(워커가 플랜의 New Surface 밖에서 새로 만들었다고 신고한 것)가 있으면 항목마다 같은 일을 하는 방법이 프레임워크·기존 코드·`conventionsFile`에 있는지 Grep으로 확인한다. 있으면 그 방법으로 교체하고 신설한 것을 지운 뒤 [Retry Log](../SKILL.md#retry-log)에 `at: "implReport"`, `cause: "convention"`으로 남긴다. 없으면 그대로 둔다. 남은 신설은 done의 컨벤션 렌즈가 다시 판단해 완료 보고에 올린다. `introduced`만으로는 phase를 멈추지 않는다.

`files`(전체 변경 파일 목록)는 done phase의 코드 리뷰와 커밋 그룹핑에 쓴다.

## 5. Integration Verification

fast는 이 절을 건너뛴다 (done에서 1회 실행한다).

[Verification Loop](../SKILL.md#verification-loop)를 `attempts.implVerify`로 수행한다. 워커의 자기 검증이 보지 못한 것을 여기서 잡는다: 전체 build, DB가 필요한 테스트, 워커 간 접점.

## 6. 기록

| speed | 기록 |
|-------|------|
| normal | Verification Loop가 남긴 `verification`·`implVerifiedClean = true`에 더해 `currentPhase = "done"` |
| fast | `verification`은 null 그대로, `implVerifiedClean = false`, `currentPhase = "done"` |

## 완료 조건

- 플랜의 모든 phase 워커가 끝났고 미해결 보고가 남아 있지 않다
- normal: lint·build·test 통과가 state에 기록됐다 / fast: `implVerifiedClean`이 false다
- `currentPhase = "done"`
