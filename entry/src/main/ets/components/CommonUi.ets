import { ExtractedEntity } from '../common/Types';

interface EntityPart {
  text: string;
  highlight: boolean;
}

@ComponentV2
export struct LockBadge {
  @Param processing: boolean = false;
  @Param onTap: () => void = () => {};

  build() {
    Stack() {
      Image($r('app.media.ic_lock'))
        .width(14)
        .height(14)
        .fillColor($r('app.color.text_tertiary'))
        .opacity(this.processing ? 0.45 : 1)
    }
    .width(24)
    .height(24)
    .borderRadius(12)
    .alignContent(Alignment.Center)
    .accessibilityText('端侧加密说明')
    .onClick(() => this.onTap())
  }
}

@ComponentV2
export struct CircleIconButton {
  @Param icon: Resource = $r('app.media.ic_more');
  @Param diameter: number = 36;
  @Param iconSize: number = 18;
  @Param label: string = '';
  @Param tone: string = 'default';
  @Param onTap: () => void = () => {};

  private bg(): ResourceColor {
    if (this.tone === 'brand') return $r('app.color.brand_primary');
    if (this.tone === 'record') return $r('app.color.record_soft');
    return $r('app.color.fill_quaternary');
  }

  private fg(): ResourceColor {
    if (this.tone === 'brand') return Color.White;
    if (this.tone === 'record') return $r('app.color.record_red');
    return $r('app.color.text_primary');
  }

  build() {
    Button({ type: ButtonType.Circle }) {
      Image(this.icon)
        .width(this.iconSize)
        .height(this.iconSize)
        .fillColor(this.fg())
    }
    .width(this.diameter)
    .height(this.diameter)
    .backgroundColor(this.bg())
    .accessibilityText(this.label)
    .onClick(() => this.onTap())
  }
}

@ComponentV2
export struct HdsSegment {
  @Param labels: string[] = [];
  @Param selected: number = 0;
  @Param onSelect: (index: number) => void = (index: number) => {};
  @Param compact: boolean = false;

  build() {
    Row() {
      ForEach(this.labels, (label: string, index: number) => {
        Row() {
          Text(label)
            .fontSize(this.compact ? 12 : 13)
            .fontWeight(this.selected === index ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selected === index ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
            .maxLines(1)
        }
        .layoutWeight(1)
        .height(this.compact ? 30 : 30)
        .borderRadius(999)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.selected === index ? $r('app.color.bg_surface') : Color.Transparent)
        .shadow(this.selected === index
          ? { radius: 3, color: '#14000000', offsetX: 0, offsetY: 1 }
          : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 })
        .onClick(() => this.onSelect(index))
      }, (label: string, index: number) => `${label}_${index}`)
    }
    .width('100%')
    .padding(2)
    .borderRadius(999)
    .backgroundColor($r('app.color.fill_quaternary'))
  }
}

@ComponentV2
export struct SubHeader {
  @Param title: string = '';
  @Param trailing: string = '';

  build() {
    Row() {
      Text(this.title)
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
      Blank()
      if (this.trailing.length > 0) {
        Text(this.trailing)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
      }
    }
    .width('100%')
    .height(36)
    .padding({ left: 4, right: 4 })
  }
}

@ComponentV2
export struct EntityText {
  @Param text: string = '';
  @Param entities: ExtractedEntity[] = [];
  @Param fontSize: number = 14.5;
  @Param lineHeight: number = 23;
  @Param color: ResourceColor = $r('app.color.text_primary');
  @Param indent: boolean = false;

  private parts(): EntityPart[] {
    const values: string[] = [];
    for (let i = 0; i < this.entities.length; i++) {
      if (this.entities[i].value.length > 0 && this.text.indexOf(this.entities[i].value) >= 0) {
        values.push(this.entities[i].value);
      }
    }
    if (values.length === 0) return [{ text: this.text, highlight: false }];
    values.sort((a: string, b: string) => b.length - a.length);
    const result: EntityPart[] = [];
    let rest: string = this.text;
    while (rest.length > 0) {
      let found: string = '';
      let index: number = -1;
      for (let i = 0; i < values.length; i++) {
        const at: number = rest.indexOf(values[i]);
        if (at >= 0 && (index < 0 || at < index)) {
          index = at;
          found = values[i];
        }
      }
      if (index < 0) {
        result.push({ text: rest, highlight: false });
        break;
      }
      if (index > 0) result.push({ text: rest.substring(0, index), highlight: false });
      result.push({ text: found, highlight: true });
      rest = rest.substring(index + found.length);
    }
    return result;
  }

  build() {
    Text() {
      ForEach(this.parts(), (part: EntityPart) => {
        if (part.highlight) {
          Span(part.text)
            .fontColor($r('app.color.brand_primary'))
            .fontWeight(FontWeight.Medium)
            .textBackgroundStyle({ color: $r('app.color.entity_bg'), radius: 3 })
        } else {
          Span(part.text)
            .fontColor(this.color)
        }
      }, (part: EntityPart, index: number) => `${index}_${part.text}`)
    }
    .fontSize(this.fontSize)
    .width('100%')
    .lineHeight(this.lineHeight)
    .fontColor(this.color)
    .textIndent(this.indent ? 29 : 0)
  }
}

@ComponentV2
export struct EmptyState {
  @Param title: string = '暂无内容';
  @Param subtitle: string = '';
  @Param actionText: string = '';
  @Param onAction: () => void = () => {};

  build() {
    Column({ space: 10 }) {
      Stack() {
        Image($r('app.media.ic_doc'))
          .width(30)
          .height(30)
          .fillColor($r('app.color.text_tertiary'))
      }
      .width(64)
      .height(64)
      .borderRadius(20)
      .backgroundColor($r('app.color.fill_quaternary'))
      .alignContent(Alignment.Center)
      Text(this.title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
      if (this.subtitle.length > 0) {
        Text(this.subtitle)
          .fontSize(12.5)
          .fontColor($r('app.color.text_tertiary'))
          .textAlign(TextAlign.Center)
          .lineHeight(19)
      }
      if (this.actionText.length > 0) {
        Button(this.actionText)
          .height(34)
          .padding({ left: 16, right: 16 })
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.brand_primary'))
          .backgroundColor($r('app.color.brand_soft'))
          .borderRadius(17)
          .onClick(() => this.onAction())
      }
    }
    .width('100%')
    .padding({ top: 60, bottom: 40, left: 24, right: 24 })
  }
}

@ComponentV2
export struct SheetTitleBar {
  @Param title: string = '';
  @Param onClose: () => void = () => {};

  build() {
    Row() {
      Text(this.title)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      Blank()
      Button({ type: ButtonType.Circle }) {
        Image($r('app.media.ic_close'))
          .width(13)
          .height(13)
          .fillColor($r('app.color.text_secondary'))
      }
      .width(30)
      .height(30)
      .backgroundColor($r('app.color.fill_quaternary'))
      .accessibilityText('关闭')
      .onClick(() => this.onClose())
    }
    .width('100%')
    .padding({ left: 20, right: 16, top: 8, bottom: 12 })
  }
}

@ComponentV2
export struct PrimaryButton {
  @Param label: string = '';
  @Param loading: boolean = false;
  @Param disabled: boolean = false;
  @Param onTap: () => void = () => {};

  build() {
    Button() {
      if (this.loading) {
        Text('处理中…')
          .fontSize(14)
          .fontColor(Color.White)
      } else {
        Text(this.label)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
      }
    }
    .width('100%')
    .height(44)
    .borderRadius(12)
    .backgroundColor(this.disabled ? $r('app.color.text_tertiary') : $r('app.color.brand_primary'))
    .enabled(!this.disabled && !this.loading)
    .onClick(() => this.onTap())
  }
}


@ComponentV2
export struct SwitchPill {
  @Param isOn: boolean = false;
  @Param onToggle: (value: boolean) => void = (value: boolean) => {};

  build() {
    Row() {
      if (this.isOn) {
        Blank()
        Circle({ width: 20, height: 20 })
          .fill(Color.White)
          .margin({ left: 2 })
      } else {
        Circle({ width: 20, height: 20 })
          .fill(Color.White)
          .margin({ right: 2 })
        Blank()
      }
    }
    .width(44)
    .height(24)
    .padding(2)
    .borderRadius(12)
    .backgroundColor(this.isOn ? $r('app.color.brand_primary') : $r('app.color.fill_strong'))
    .onClick(() => this.onToggle(!this.isOn))
  }
}
