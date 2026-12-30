export type WaterfallCell = {
  index: number;
  x: number;
  y: number;
  width: number;
  height: number;
};

export type WaterfallLayout = {
  cells: WaterfallCell[];
  totalHeight: number;
  rowHeight: number;
  columnWidth: number;
};

/** 双列瀑布流：按宽高比贪心放进较矮的一列，坐标即内容坐标。 */
export function buildWaterfall(
  aspects: number[],
  columns: number,
  width: number,
  spacing: number,
  inset: number
): WaterfallLayout {
  const columnCount = Math.max(columns, 1);
  const available = Math.max(width - inset * 2 - spacing * (columnCount - 1), 1);
  const columnWidth = available / columnCount;

  const columnHeights = new Array(columnCount).fill(0);
  const cells: WaterfallCell[] = [];
  let heightSum = 0;

  aspects.forEach((rawAspect, index) => {
    const aspect = Math.min(Math.max(rawAspect || 0.75, 0.3), 3);
    let column = 0;
    for (let i = 1; i < columnCount; i += 1) {
      if (columnHeights[i] < columnHeights[column]) column = i;
    }
    const height = Math.round(columnWidth / aspect);
    cells.push({
      index,
      x: inset + column * (columnWidth + spacing),
      y: columnHeights[column],
      width: columnWidth,
      height,
    });
    columnHeights[column] += height + spacing;
    heightSum += height;
  });

  const totalHeight = Math.max(Math.max(...columnHeights, 0) - spacing, 0);
  const rowHeight = aspects.length === 0 ? 200 : heightSum / aspects.length + spacing;

  return { cells, totalHeight, rowHeight, columnWidth };
}
