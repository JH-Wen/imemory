// iMemory：地点的本地化名称与「足迹」聚合（见 services/imemory-place.service.ts）。
import { createZodDto } from '@immich/nestjs-standard-schema/zod';
import z from 'zod';

const ImemoryFootprintQuerySchema = z
  .object({
    language: z
      .string()
      .max(35)
      .optional()
      .describe('Display language (BCP 47, e.g. zh-CN, ja, en). Unsupported languages keep the original names.'),
  })
  .meta({ id: 'ImemoryFootprintQueryDto' });

const ImemoryPlaceNameSchema = z
  .object({
    city: z.string().describe('City name as stored in the asset metadata'),
    name: z.string().describe('Localized display name'),
    regionKey: z
      .string()
      .optional()
      .describe('Key of the region this city belongs to (same keys as regions[].key), for grouping the places list'),
    regionName: z.string().optional().describe('Localized name of that region'),
  })
  .meta({ id: 'ImemoryPlaceNameDto' });

const ImemoryFootprintPlaceSchema = z
  .object({
    city: z.string().describe('City name as stored in the asset metadata'),
    name: z.string().describe('Localized display name'),
    count: z.int().min(0).describe('Number of own assets in this city'),
  })
  .meta({ id: 'ImemoryFootprintPlaceDto' });

const ImemoryFootprintRegionSchema = z
  .object({
    key: z.string().describe('Stable region key (prefecture, prefecture-level city or place)'),
    name: z.string().describe('Localized display name'),
    latitude: z.number().meta({ format: 'double' }).describe('Photo-weighted mean latitude'),
    longitude: z.number().meta({ format: 'double' }).describe('Photo-weighted mean longitude'),
    count: z.int().min(0).describe('Number of own assets in this region'),
    firstSeen: z.string().meta({ format: 'date-time' }).describe('Earliest asset date in this region'),
    places: z.array(ImemoryFootprintPlaceSchema).describe('Cities in this region, most assets first'),
  })
  .meta({ id: 'ImemoryFootprintRegionDto' });

const ImemoryFootprintResponseSchema = z
  .object({
    regions: z.array(ImemoryFootprintRegionSchema).describe('Visited regions, earliest first'),
    places: z.array(ImemoryPlaceNameSchema).describe('Localized names for every city in the places list'),
  })
  .meta({ id: 'ImemoryFootprintResponseDto' });

export class ImemoryFootprintQueryDto extends createZodDto(ImemoryFootprintQuerySchema) {}
export class ImemoryPlaceNameDto extends createZodDto(ImemoryPlaceNameSchema) {}
export class ImemoryFootprintPlaceDto extends createZodDto(ImemoryFootprintPlaceSchema) {}
export class ImemoryFootprintRegionDto extends createZodDto(ImemoryFootprintRegionSchema) {}
export class ImemoryFootprintResponseDto extends createZodDto(ImemoryFootprintResponseSchema) {}
