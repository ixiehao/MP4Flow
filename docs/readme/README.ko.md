# MP4Flow

[English](../../README.md) · [简体中文](README.zh-CN.md) · [Français](README.fr.md) · [Русский](README.ru.md) · [Español](README.es.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

<p align="center"><img src="../promotion/mp4flow-overview-ko.webp" width="790" alt="MP4Flow — MP4로 변환하고 간편하게 편집하세요. 동영상 일괄 변환, 자르기, 크롭, 병합."></p>

**가볍고 쓰기 쉬운 macOS용 동영상 편집 및 변환 앱입니다.** 무료 오픈 소스, 로컬 처리. 필요할 때 호환 재생 엔진을 별도로 설치할 수 있습니다. 변환에는 별도의 FFmpeg 및 ffprobe 설치가 필요할 수 있습니다.

[**Mac용 다운로드**](https://github.com/ixiehao/MP4Flow/releases/latest) · [공식 사이트](https://ixiehao.github.io/MP4Flow/ko/) · [문제 신고](https://github.com/ixiehao/MP4Flow/issues/new/choose)

**사용 환경:** macOS 13+ · Apple Silicon 또는 Intel Mac · FFmpeg와 ffprobe (아래 설치 방법 참고).

<img src="../../website/assets/screens/mp4flow-v150-queue-ko-1120.webp" alt="한국어 MP4Flow에서 Tears of Steel 클립을 변환 대기열에 추가한 화면" width="790" />

## 주요 기능

| 기능 | 할 수 있는 일 |
| --- | --- |
| **스마트 변환** | 영상 하나도 여러 개도 MP4로 변환해요. 가능하면 재인코딩 없이 복사하고, 지원 시 하드웨어 가속을 사용해요. |
| **동영상 병합** | 편집하지 않은 영상을 대기열 순서대로 합쳐요. 형식이 맞으면 바로 병합하고, 다르면 재인코딩으로 통일할 수 있어요. |
| **내보내기 설정** | 목표 용량과 오디오 트랙을 선택하고 텍스트 자막을 유지하거나 영상에 입힙니다. |
| **대기열 복원** | 대기열과 설정을 저장합니다. 다시 열어 미완료 작업을 처음부터 시작할 수 있습니다. |
| **구간 자르기** | **구간 자르기 → 여러 구간**을 여세요. 동영상을 여러 지점에서 나누고 구간별로 미리 보기, 삭제 또는 복원할 수 있어요. 남긴 구간은 하나의 MP4로 내보냅니다. 미리 보기 위에서 마우스 휠이나 트랙패드로 재생 위치를 옮기고, Option 키를 누른 채 미세 조정할 수 있어요. |
| **화면 자르기** | 프레임을 드래그하거나 크기를 입력해 불필요한 가장자리를 제거하세요. |
| **회전** | 화면 비율을 유지하며 90° 또는 180° 회전합니다. |
| **화면 비율 보정** | 늘어난 영상을 보정해요. 실시간 미리보기와 기본·사용자 지정 비율을 지원해요. |
| **영상 밝게** | 밝기와 어두운 영역을 부드럽게 조정해요. 편집하며 결과를 바로 확인하세요. |
| **약한 노이즈 제거** | 어두운 장면의 거친 노이즈를 줄여요. 필요할 때만 약한 노이즈 제거를 켜세요. |

[NextFramePlayer](https://github.com/ixiehao/NextFramePlayer)는 프레임 단위로 정밀하게 탐색할 수 있는 macOS 네이티브 동영상 플레이어입니다. NextFramePlayerKit 0.3.1가 MP4Flow의 구간 자르기 미리 보기를 지원합니다.

대기열의 **영상 편집**에서 화면을 자르거나 비율을 보정하세요. 밝기와 노이즈 제거는 **화면 조정**에 있어요. **적용**한 뒤 **시작**을 눌러 내보내세요.

화면 조정은 재인코딩이 필요하며 HDR은 지원하지 않아요. 노이즈 제거는 기본으로 꺼져 있고 디테일이 조금 부드러워질 수 있어요.

출력 해상도도 바꿀 수 있어요. 영상은 모두 내 Mac에서 처리해요.

## 다운로드와 설치

1. **앱을 설치하세요.** [최신 버전 페이지](https://github.com/ixiehao/MP4Flow/releases/latest). Mac 칩에 맞는 DMG를 열고 앱을 응용 프로그램으로 드래그하세요. 두 버전 모두 Developer ID 서명과 Apple 공증을 완료했습니다. Intel 버전은 Rosetta에서 검증했으며 Intel 실기기 및 이전 지원 macOS 검증은 남아 있습니다.

선택형 호환 백엔드는 LGPL 2.1 이상인 FFmpeg와 libmpv를 사용합니다. 라이선스와 로컬 교체 안내는 앱에 포함되며, 대응 소스와 패치 및 빌드 도구는 같은 릴리스에서 별도로 받을 수 있습니다. [대응 소스 및 빌드 도구](https://github.com/ixiehao/MP4Flow/releases/latest).

필요한 경우 도움말 메뉴 또는 자르기 창에서 선택형 호환 엔진을 설치하세요.

2. **FFmpeg와 ffprobe를 설정하세요.** MP4Flow를 열고 메뉴 막대에서 ‘도움말 → 의존성 확인…’를 선택하세요.

   - **Homebrew가 이미 있나요?** 도구가 없으면 ‘의존성 설치’를 누르세요.
   - **Homebrew가 없나요?** 공식 안내에 따라 설치하고 ‘Next steps’가 표시되면 완료하세요. MP4Flow로 돌아와 ‘의존성 설치’를 누르세요. [Homebrew 웹사이트 열기](https://brew.sh/)

   MP4Flow가 FFmpeg와 ffprobe를 자동으로 다시 확인합니다. 두 도구가 준비되면 변환을 시작할 수 있습니다. [Homebrew 시스템 요구 사항](https://docs.brew.sh/Installation#macos-requirements)

3. **첫 영상을 변환하세요.** MP4Flow에 영상을 추가하고 **스마트 변환**을 유지한 채 화질을 고른 다음 **시작**을 누르세요.

기본 저장 위치는 원본 영상과 같은 폴더이며 기존 파일을 덮어쓰지 않아요. **폴더 열기**로 결과를 확인하세요. 앱 언어는 Mac 메뉴 막대의 **언어**에서 바꾸거나 **시스템 설정 따르기**를 선택할 수 있어요.

## 기능 미리보기

| **구간 자르기** | **화면 자르기** |
| :---: | :---: |
| <img src="../../website/assets/screens/mp4flow-v162-trim-ko-840.webp" alt="구간 자르기 — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-crop-ko-840.webp" alt="화면 자르기 — MP4Flow · Tears of Steel" width="405" /> |
| **화면 비율 보정** | **밝기와 노이즈 감소** |
| <img src="../../website/assets/screens/mp4flow-v150-aspect-ko-840.webp" alt="화면 비율 보정 — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-adjust-ko-840.webp" alt="밝기와 노이즈 감소 — MP4Flow · Tears of Steel" width="405" /> |

**내보내기 설정**

<img src="../../website/assets/screens/mp4flow-v161-export-ko-960.webp" alt="내보내기 설정 — MP4Flow" width="620" />

시연 영상: [Tears of Steel](https://mango.blender.org/) · (CC) Blender Foundation | mango.blender.org · [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). 영화 일부를 편집했으며 화면 사진은 가장자리를 자르고 축소했습니다. [미디어 출처](../MEDIA-CREDITS.md).

## 도움이 필요하세요?

- **FFmpeg나 ffprobe를 찾지 못하나요?** 설치 후 **환경 점검 → 다시 확인**을 누르세요. MP4Flow에는 이 도구들이 포함되어 있지 않아요.
- Developer ID 서명 및 Apple 공증 완료.
- **변환에 실패했나요?** **재시도**를 눌러 보세요. 편집이나 스마트 확대에 실패하면 먼저 **스마트 변환**으로 새 MP4를 만든 뒤 그 파일을 추가해 다시 시도하세요. 계속 실패하면 macOS와 앱 버전, 오류 내용을 함께 [알려 주세요](https://github.com/ixiehao/MP4Flow/issues/new/choose). 비공개 영상은 첨부하지 마세요.

## 변환 전에 알아두세요

표지 이미지를 제외하고 첫 번째 실제 영상과 모든 오디오 트랙을 기본으로 유지합니다. **내보내기 설정**에서 오디오, 텍스트 자막, 목표 용량을 선택하세요. 용량은 예상치이며 압축하면 화질이 저하될 수 있습니다. 컨테이너 메타데이터와 챕터는 기본으로 제거합니다. 제목, 작성자, 챕터를 남기려면 같은 화면에서 유지할 수 있습니다.

텍스트 자막을 입히려면 libass 지원 FFmpeg(예: `brew install ffmpeg-full`)가 필요합니다. 자막은 기본으로 제외됩니다. 대기열과 설정은 이 Mac에 저장되며, **시작**을 눌러야 미완료 작업을 처음부터 다시 처리합니다.

<details>
<summary>선택 기능: 스마트 확대</summary>

실험적 기능으로, Apple Silicon과 macOS 27+, Apple VideoToolbox가 지원하는 확대 배율이 필요해요. 화면 자르기, 회전, 비율 보정, 화면 조정과 동시에 사용할 수 없어요. 처음 사용할 때 macOS가 시스템 모델을 다운로드할 수 있어요. 일반적인 해상도 변경은 사라진 디테일을 복원하지 않아요.

</details>

## 오픈 소스와 라이선스

개발자: [ixiehao](https://github.com/ixiehao) · [MIT 라이선스](../../LICENSE). macOS 시스템 글꼴과 [Tabler Icons Outline](https://github.com/tabler/tabler-icons)([MIT 고지](../../AppResources/ASSET_NOTICES.md))을 사용해요. FFmpeg는 별도로 설치하며 라이선스는 해당 빌드에 따라 달라요.

[소스에서 빌드](../DEVELOPMENT.md) · [개발에 참여](../CONTRIBUTING.md) · [개인정보 보호](../legal/PRIVACY.md) · [타사 고지](../legal/NOTICE.md)
